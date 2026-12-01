import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'test_db_setup.dart';

Loan _loan({
  String name = 'Phone case',
  String provider = 'Atome',
  double amount = 83.33,
  int total = 3,
  int paid = 0,
  DateTime? due,
  int dueDay = 15,
  int? walletId,
}) =>
    Loan(
      name: name,
      provider: provider,
      installmentAmount: amount,
      totalInstallments: total,
      paidInstallments: paid,
      nextDueDate: due ?? DateTime(2026, 12, 15),
      dueDay: dueDay,
      walletId: walletId,
    );

void main() {
  useTemporaryDatabases();
  final db = DatabaseHelper();

  /// A fresh account (own database file) with its default wallet id.
  Future<int> freshAccount() async {
    await db.useUser(uniqueUser('loan'));
    return (await db.getWallets()).first['id'] as int;
  }

  group('saving plans', () {
    test('insert, read back, update and delete', () async {
      await freshAccount();
      final id = await db.insertLoan(_loan());

      var all = await db.getLoans();
      expect(all.length, 1);
      expect(all.single.id, id);
      expect(all.single.name, 'Phone case');
      expect(all.single.installmentAmount, 83.33);
      expect(all.single.nextDueDate, DateTime(2026, 12, 15));

      await db.updateLoan(
          all.single.copyWith(name: 'Phone case (blue)', reminderDays: 3));
      all = await db.getLoans();
      expect(all.single.name, 'Phone case (blue)');
      expect(all.single.reminderDays, 3);

      await db.deleteLoan(id);
      expect(await db.getLoans(), isEmpty);
    });

    test('unfinished plans first by due date, finished plans last', () async {
      await freshAccount();
      await db.insertLoan(_loan(name: 'late', due: DateTime(2026, 12, 25)));
      await db.insertLoan(_loan(name: 'done', paid: 3, due: DateTime(2026, 1, 1)));
      await db.insertLoan(_loan(name: 'soon', due: DateTime(2026, 12, 5)));

      final names = (await db.getLoans()).map((l) => l.name).toList();
      expect(names, ['soon', 'late', 'done']);
    });

    test('plans belong to the account they were saved in', () async {
      await freshAccount();
      await db.insertLoan(_loan(name: 'mine'));
      await freshAccount();
      expect(await db.getLoans(), isEmpty);
    });
  });

  group('paying an instalment', () {
    test('records a BNPL expense and moves the plan on', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(_loan());

      final updated = await db.payLoanInstallment(id, walletId: wallet);
      expect(updated!.paidInstallments, 1);
      expect(updated.nextDueDate, DateTime(2027, 1, 15));

      final txs = await db.getTransactions(walletId: wallet);
      expect(txs.length, 1);
      expect(txs.single['category'], 'BNPL');
      expect(txs.single['amount'], -83.33);
      expect(txs.single['title'], 'Atome: Phone case');
      expect(txs.single['note'], 'Instalment 1 of 3');
      expect(txs.single['wallet_id'], wallet);

      // The saved plan matches what was returned.
      final saved = (await db.getLoans()).single;
      expect(saved.paidInstallments, 1);
      expect(saved.nextDueDate, DateTime(2027, 1, 15));
    });

    test('the wallet balance goes down by the instalment', () async {
      final wallet = await freshAccount();
      final before = await db.getTotalBalance(walletId: wallet);
      final id = await db.insertLoan(_loan(amount: 120));
      await db.payLoanInstallment(id, walletId: wallet);
      expect(await db.getTotalBalance(walletId: wallet), before - 120);
    });

    test('bank financing is filed under Bills, not BNPL', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(
          _loan(provider: 'Bank financing', name: 'Laptop', amount: 400));
      await db.payLoanInstallment(id, walletId: wallet);
      final tx = (await db.getTransactions(walletId: wallet)).single;
      expect(tx['category'], 'Bills');
      expect(tx['title'], 'Bank financing: Laptop');
    });

    test('can mark paid without recording an expense', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(_loan());
      final updated =
          await db.payLoanInstallment(id, recordExpense: false, walletId: wallet);
      expect(updated!.paidInstallments, 1);
      expect(await db.getTransactions(walletId: wallet), isEmpty);
    });

    test('uses the plan\'s own wallet when none is given', () async {
      final first = await freshAccount();
      final second = await db.insertWallet({
        'name': 'Maybank',
        'type': 'bank',
        'color': 0xFF00796B,
        'icon': 'wallet',
        'startingBalance': 0.0,
        'createdAt': DateTime.now().toIso8601String(),
      });
      final id = await db.insertLoan(_loan(walletId: second));
      await db.payLoanInstallment(id);

      expect(await db.getTransactions(walletId: second), hasLength(1));
      expect(await db.getTransactions(walletId: first), isEmpty);
    });

    test('the last payment finishes the plan', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(_loan(total: 2, paid: 1));
      final done = await db.payLoanInstallment(id, walletId: wallet);

      expect(done!.isCompleted, isTrue);
      expect(done.nextDueDate, isNull);
      expect((await db.getLoans()).single.isCompleted, isTrue);
    });

    test('a finished plan cannot be paid again (no extra expense)', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(_loan(total: 1));
      await db.payLoanInstallment(id, walletId: wallet);
      final again = await db.payLoanInstallment(id, walletId: wallet);

      expect(again!.paidInstallments, 1);
      expect(await db.getTransactions(walletId: wallet), hasLength(1));
    });

    test('a plan that does not exist returns null and records nothing',
        () async {
      final wallet = await freshAccount();
      expect(await db.payLoanInstallment(99999, walletId: wallet), isNull);
      expect(await db.getTransactions(walletId: wallet), isEmpty);
    });

    test('three payments in a row walk the due date month by month', () async {
      final wallet = await freshAccount();
      final id = await db.insertLoan(
          _loan(total: 3, dueDay: 31, due: DateTime(2027, 1, 31)));

      final dues = <DateTime?>[];
      for (var i = 0; i < 3; i++) {
        dues.add((await db.payLoanInstallment(id, walletId: wallet))!.nextDueDate);
      }
      expect(dues, [DateTime(2027, 2, 28), DateTime(2027, 3, 31), null]);
      expect(await db.getTransactions(walletId: wallet), hasLength(3));
    });
  });

  group('upgrading an older database', () {
    // Matches DatabaseHelper's file naming for a username.
    String fileFor(String user) {
      final hex = user.codeUnits
          .map((c) => c.toRadixString(16).padLeft(4, '0'))
          .join();
      return 'finai_u_$hex.db';
    }

    test('version 7 data survives and gains payment method, loans, photo',
        () async {
      final user = uniqueUser('old');
      final path = p.join(await getDatabasesPath(), fileFor(user));

      // An account database as it was before loans and payment methods.
      final old = await databaseFactory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (d, _) async {
            await d.execute('''
              CREATE TABLE transactions(
                id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT,
                category TEXT, amount REAL, date TEXT, isScanned INTEGER,
                note TEXT, account TEXT, wallet_id INTEGER, receiptPath TEXT)
            ''');
            await d.insert('transactions', {
              'title': 'Nasi lemak',
              'category': 'Food',
              'amount': -8.0,
              'date': '2026-11-30T12:00:00.000',
              'isScanned': 0,
            });
            await d.execute('''
              CREATE TABLE user_profile(
                id INTEGER PRIMARY KEY, name TEXT, monthlyIncome REAL,
                currency TEXT DEFAULT 'RM')
            ''');
            await d.insert('user_profile',
                {'id': 1, 'name': 'Old Name', 'monthlyIncome': 1500.0});
          },
        ),
      );
      await old.close();

      await db.useUser(user);
      final rows = await db.getTransactions();
      expect(rows.length, 1);
      expect(rows.single['title'], 'Nasi lemak');
      expect(rows.single['amount'], -8.0);
      expect(rows.single['paymentMethod'], isNull); // old rows have none

      // The new column and table work.
      await db.insertTransaction({
        'title': 'Teh',
        'category': 'Food',
        'amount': -2.0,
        'date': '2026-12-01T09:00:00.000',
        'isScanned': 0,
        'paymentMethod': 'qr',
      });
      final qr = (await db.getTransactions())
          .where((t) => t['paymentMethod'] == 'qr');
      expect(qr.length, 1);

      expect(await db.getLoans(), isEmpty);
      await db.insertLoan(_loan());
      expect(await db.getLoans(), hasLength(1));

      // The profile survived and can now hold a photo.
      var profile = (await db.getProfile())!;
      expect(profile['name'], 'Old Name');
      expect(profile['monthlyIncome'], 1500.0);
      expect(profile['photoPath'], isNull);
      await db.setProfilePhoto('/some/photo.jpg');
      profile = (await db.getProfile())!;
      expect(profile['photoPath'], '/some/photo.jpg');
      expect(profile['name'], 'Old Name');

      final dbh = await db.database;
      expect(await dbh.getVersion(), 10);
    });
  });
}
