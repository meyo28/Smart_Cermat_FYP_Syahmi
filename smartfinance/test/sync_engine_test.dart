import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:smartfinance/services/sync_engine.dart';
import 'test_db_setup.dart';

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

/// Two "phones" are two local databases sharing one fake cloud.
void main() {
  useTemporaryDatabases();
  final db = DatabaseHelper();
  late _FakeCloud cloud;
  late String phoneA, phoneB;

  setUp(() {
    cloud = _FakeCloud();
    phoneA = uniqueUser('a');
    phoneB = uniqueUser('b');
  });

  Future<SyncResult> sync(String phone) async {
    await db.useUser(phone);
    return SyncEngine(await db.database, cloud).run();
  }

  Future<List<Map<String, Object?>>> rows(String phone, String table) async {
    await db.useUser(phone);
    return (await db.database).query(table, orderBy: 'id');
  }

  /// Phone A with a wallet and one expense, already in the cloud.
  Future<int> startOnA() async {
    await db.useUser(phoneA);
    final wallet = (await db.getWallets()).first['id'] as int;
    await db.updateWallet(wallet, {'name': 'Maybank', 'startingBalance': 100});
    await db.insertTransaction({
      'title': 'Lunch',
      'amount': -12.0,
      'date': '2026-12-10T12:00:00.000',
      'wallet_id': wallet,
      'receiptPath': '/phone-a/receipt.jpg',
    });
    await sync(phoneA);
    return wallet;
  }

  test('a new phone gets the records, without a second Cash wallet', () async {
    await startOnA();
    final result = await sync(phoneB);

    expect(result.changed, isTrue);
    expect(result.receivedWallets, isTrue);
    final wallets = await rows(phoneB, 'wallets');
    expect(wallets.map((w) => w['name']), ['Maybank']);
    final tx = (await rows(phoneB, 'transactions')).single;
    expect(tx['wallet_id'], wallets.single['id']);
    expect(tx['receiptPath'], isNull, reason: 'photos stay on their phone');
    expect(await db.getWalletBalance(wallets.single['id'] as int), 88);
  });

  test('syncing again changes and uploads nothing', () async {
    await startOnA();
    await sync(phoneB);
    final uploads = cloud.uploads;

    for (final phone in [phoneA, phoneB, phoneA]) {
      expect((await sync(phone)).changed, isFalse);
    }
    expect(cloud.uploads, uploads);
    expect(await rows(phoneA, 'wallets'), hasLength(1));
  });

  test("a first phone's own Cash wallet survives its second sync", () async {
    await sync(phoneA);
    final before = (await rows(phoneA, 'wallets')).single['id'];
    await sync(phoneA);
    expect((await rows(phoneA, 'wallets')).single['id'], before);
  });

  test('edits and deletions travel both ways', () async {
    await startOnA();
    await sync(phoneB);

    await tick();
    final onB = (await rows(phoneB, 'transactions')).single['id'] as int;
    await db.updateTransaction(onB, {'amount': -15.0});
    await sync(phoneB);
    await sync(phoneA);
    var tx = (await rows(phoneA, 'transactions')).single;
    expect(tx['amount'], -15);
    expect(tx['receiptPath'], '/phone-a/receipt.jpg');

    await tick();
    await db.useUser(phoneA);
    await db.deleteTransaction(tx['id'] as int);
    await sync(phoneA);
    await sync(phoneB);
    expect(await rows(phoneB, 'transactions'), isEmpty);
  });

  test('the newer edit wins, whichever phone syncs first', () async {
    await startOnA();
    await sync(phoneB);
    for (final newerSyncsFirst in [true, false]) {
      await tick();
      await db.useUser(phoneA);
      final a = (await db.getTransactions()).single['id'] as int;
      await db.updateTransaction(a, {'title': 'older'});
      await tick();
      await db.useUser(phoneB);
      final b = (await db.getTransactions()).single['id'] as int;
      await db.updateTransaction(b, {'title': 'newer $newerSyncsFirst'});

      final order = newerSyncsFirst ? [phoneB, phoneA] : [phoneA, phoneB];
      for (final phone in [...order, ...order]) {
        await sync(phone);
      }
      for (final phone in [phoneA, phoneB]) {
        expect((await rows(phone, 'transactions')).single['title'],
            'newer $newerSyncsFirst');
      }
    }
  });

  test('a failed upload is tried again', () async {
    cloud.offline = true;
    await expectLater(startOnA(), throwsException);
    cloud.offline = false;
    await sync(phoneA);
    await sync(phoneB);
    expect(await rows(phoneB, 'transactions'), hasLength(1));
  });

  test('an entry added to a wallet deleted elsewhere is not lost', () async {
    await db.useUser(phoneA);
    final spare = await db.insertWallet({'name': 'Trip'});
    await sync(phoneA);
    await sync(phoneB);

    final trip = (await rows(phoneB, 'wallets'))
        .firstWhere((w) => w['name'] == 'Trip')['id'] as int;
    await db.insertTransaction(
        {'title': 'Taxi', 'amount': -9.0, 'wallet_id': trip});

    await tick();
    await db.useUser(phoneA);
    await db.deleteWallet(spare);
    await sync(phoneA);
    await sync(phoneB);
    await sync(phoneA);

    for (final phone in [phoneA, phoneB]) {
      final wallet = (await rows(phone, 'wallets')).single['id'];
      expect((await rows(phone, 'transactions')).single['wallet_id'], wallet);
    }
  });

  test('budgets, goals, loans and the profile reach a new phone', () async {
    final wallet = await startOnA();
    await db.upsertBudget('Food', 300, '2026-12', walletId: wallet);
    await db.insertGoal(
        {'name': 'Laptop', 'target': 3000, 'saved': 50, 'imagePath': '/a.jpg'});
    await db.insertLoan(Loan(
      name: 'Phone',
      provider: 'Atome',
      installmentAmount: 50,
      totalInstallments: 3,
      paidInstallments: 1,
      nextDueDate: DateTime(2026, 12, 15),
      dueDay: 15,
      walletId: wallet,
    ));
    await db.saveProfile({'name': 'Ali', 'monthlyIncome': 2000});
    await sync(phoneA);

    // What a first Google sign-in leaves on a new phone.
    await db.useUser(phoneB);
    await db.saveProfile(
        {'name': 'Google Name', 'updatedAt': '1970-01-01T00:00:00.000Z'});
    await sync(phoneB);

    final walletB = (await rows(phoneB, 'wallets')).single['id'];
    expect((await rows(phoneB, 'budgets')).single['wallet_id'], walletB);
    final goal = (await rows(phoneB, 'goals')).single;
    expect([goal['name'], goal['saved'], goal['imagePath']], ['Laptop', 50, null]);
    final loan = (await rows(phoneB, 'loans')).single;
    expect([loan['paidInstallments'], loan['wallet_id']], [1, walletB]);
    final profile = (await rows(phoneB, 'user_profile')).single;
    expect([profile['name'], profile['monthlyIncome']], ['Ali', 2000]);

    await tick();
    await db.saveProfile({'monthlyIncome': 2500});
    await sync(phoneB);
    await sync(phoneA);
    expect((await rows(phoneA, 'user_profile')).single['monthlyIncome'], 2500);
  });

  test('the same budget set on two phones leaves only the newer', () async {
    final wallet = await startOnA();
    await sync(phoneB);
    final walletB = (await rows(phoneB, 'wallets')).single['id'] as int;

    await db.useUser(phoneA);
    await db.upsertBudget('Food', 300, '2026-12', walletId: wallet);
    await tick();
    await db.useUser(phoneB);
    await db.upsertBudget('Food', 400, '2026-12', walletId: walletB);

    for (final phone in [phoneA, phoneB, phoneA, phoneB]) {
      await sync(phone);
    }
    for (final phone in [phoneA, phoneB]) {
      expect((await rows(phone, 'budgets')).map((b) => b['monthlyLimit']), [400]);
    }
  });
}

class _FakeCloud implements RemoteStore {
  final tables = <String, Map<String, (int, Map<String, Object?>)>>{};
  int _clock = 0;
  int uploads = 0;
  bool offline = false;

  @override
  Future<RemoteChanges> changesSince(String table, String? cursor) async {
    final after = int.parse(cursor ?? '0');
    final news = (tables[table] ?? {}).entries
        .where((e) => e.value.$1 > after)
        .toList()
      ..sort((a, b) => a.value.$1.compareTo(b.value.$1));
    return RemoteChanges({for (final e in news) e.key: e.value.$2},
        news.isEmpty ? null : '${news.last.value.$1}');
  }

  @override
  Future<void> upload(
      String table, Map<String, Map<String, Object?>> records) async {
    if (offline) throw Exception('offline');
    uploads += records.length;
    records.forEach((uuid, data) {
      tables.putIfAbsent(table, () => {})[uuid] = (++_clock, data);
    });
  }
}
