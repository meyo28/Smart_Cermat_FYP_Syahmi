import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'test_db_setup.dart';

/// Long enough for the next change to get a later time.
Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  useTemporaryDatabases();
  final db = DatabaseHelper();

  Future<List<Map<String, Object?>>> rows(String table) async =>
      (await db.database).query(table);

  Future<Set<String>> deletedFrom(String table) async => {
        for (final r in await (await db.database).query('sync_deletions',
            where: 'tableName = ?', whereArgs: [table]))
          r['uuid'] as String,
      };

  /// A fresh account with one record in every synced table.
  Future<int> filledAccount() async {
    await db.useUser(uniqueUser('sync'));
    final wallet = (await db.getWallets()).first['id'] as int;
    await db.insertTransaction({
      'title': 'Lunch',
      'amount': -12.0,
      'date': DateTime(2026, 12, 10).toIso8601String(),
      'wallet_id': wallet,
    });
    await db.upsertBudget('Food', 300, '2026-12', walletId: wallet);
    await db.insertGoal({'name': 'Laptop', 'target': 3000, 'saved': 0});
    await db.insertLoan(const Loan(
      name: 'Phone',
      provider: 'Atome',
      installmentAmount: 50,
      totalInstallments: 3,
      paidInstallments: 0,
      nextDueDate: null,
      dueDay: 15,
    ));
    await db.saveProfile({'name': 'Ali'});
    return wallet;
  }

  test('every new record gets its own uuid and time', () async {
    await filledAccount();
    final uuids = <String>{};
    for (final t in DatabaseHelper.syncedTables) {
      final r = (await rows(t)).single;
      expect(r['uuid'],
          t == 'user_profile' ? 'profile' : matches(RegExp(r'^[0-9a-f]{32}$')),
          reason: t);
      expect(DateTime.parse(r['updatedAt'] as String).isUtc, isTrue, reason: t);
      uuids.add(r['uuid'] as String);
    }
    expect(uuids.length, DatabaseHelper.syncedTables.length);
  });

  test('an edit moves the time on and keeps the uuid', () async {
    await filledAccount();
    final before = (await rows('transactions')).single;
    await tick();
    await db.updateTransaction(before['id'] as int, {'amount': -15.0});
    final after = (await rows('transactions')).single;

    expect(after['uuid'], before['uuid']);
    expect((after['updatedAt'] as String).compareTo(before['updatedAt'] as String),
        greaterThan(0));
  });

  test('a uuid and time that are given (from the cloud) are kept', () async {
    await db.useUser(uniqueUser('sync'));
    final raw = await db.database;
    const time = '2026-01-02T03:04:05.000Z';
    final id = await db.insertGoal({'name': 'A', 'uuid': 'abc', 'updatedAt': time});

    var goal = (await rows('goals')).single;
    expect([goal['uuid'], goal['updatedAt']], ['abc', time]);

    const later = '2026-02-02T03:04:05.000Z';
    await raw.update('goals', {'name': 'B', 'updatedAt': later},
        where: 'id = ?', whereArgs: [id]);
    goal = (await rows('goals')).single;
    expect(goal['updatedAt'], later);
  });

  test('deleting records notes their uuids', () async {
    await filledAccount();
    for (final t in ['transactions', 'budgets', 'goals', 'loans']) {
      final r = (await rows(t)).single;
      final id = r['id'] as int;
      await switch (t) {
        'transactions' => db.deleteTransaction(id),
        'budgets' => db.deleteBudget(id),
        'goals' => db.deleteGoal(id),
        _ => db.deleteLoan(id),
      };
      expect(await rows(t), isEmpty, reason: t);
      expect(await deletedFrom(t), {r['uuid']}, reason: t);
    }
  });

  test('deleting a wallet notes it and everything in it', () async {
    final wallet = await filledAccount();
    await db.insertWallet({'name': 'Bank'});
    final tx = (await rows('transactions')).single['uuid'];
    final budget = (await rows('budgets')).single['uuid'];

    expect(await db.deleteWallet(wallet), isTrue);

    expect(await deletedFrom('wallets'), hasLength(1));
    expect(await deletedFrom('transactions'), {tx});
    expect(await deletedFrom('budgets'), {budget});
  });

  test('upgrading from version 11 keeps the data and fills it in', () async {
    final user = uniqueUser('old');
    final hex =
        user.codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join();
    final old = await openDatabase(
      p.join(await getDatabasesPath(), 'finai_u_$hex.db'),
      version: 11,
      onCreate: (d, _) async {
        for (final sql in [
          'CREATE TABLE wallets(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, startingBalance REAL DEFAULT 0)',
          'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, amount REAL, date TEXT, wallet_id INTEGER, receiptPath TEXT)',
          'CREATE TABLE budgets(id INTEGER PRIMARY KEY AUTOINCREMENT, category TEXT, monthlyLimit REAL, month TEXT, wallet_id INTEGER)',
          'CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)',
          'CREATE TABLE loans(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL)',
          'CREATE TABLE user_profile(id INTEGER PRIMARY KEY, name TEXT, photoPath TEXT)',
        ]) {
          await d.execute(sql);
        }
        await d.insert('wallets', {'name': 'Cash'});
        await d.insert('transactions', {'title': 'One', 'amount': -1.0, 'wallet_id': 1});
        await d.insert('transactions', {'title': 'Two', 'amount': -2.0, 'wallet_id': 1});
      },
    );
    await old.close();

    await db.useUser(user);

    final txs = await rows('transactions');
    expect(txs.map((t) => t['title']), ['One', 'Two']);
    expect(await db.getWalletBalance(1), -3.0);
    expect({for (final t in txs) t['uuid']}, hasLength(2));
    expect(txs.every((t) => t['uuid'] != null && t['updatedAt'] != null), isTrue);
    expect(await rows('sync_deletions'), isEmpty);

    await db.deleteTransaction(1);
    expect(await deletedFrom('transactions'), {txs.first['uuid']});
  });
}
