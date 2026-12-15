import 'package:sqflite/sqflite.dart';
import 'receipt_storage.dart';

/// The cloud side of a sync, for one user. Kept behind an interface so tests
/// can use a fake.
abstract class RemoteStore {
  /// Records saved in [table] after [cursor] (everything when it is null),
  /// oldest first.
  Future<RemoteChanges> changesSince(String table, String? cursor);

  /// Saves records, keyed by uuid.
  Future<void> upload(String table, Map<String, Map<String, Object?>> records);
}

class RemoteChanges {
  /// Records keyed by uuid, in the order they were saved.
  final Map<String, Map<String, Object?>> records;

  /// Where to continue next time; null when there is nothing new.
  final String? cursor;
  const RemoteChanges(this.records, this.cursor);
}

class SyncResult {
  /// Something on this phone changed, so screens should reload.
  final bool changed;

  /// Wallets arrived from the cloud, so this is not a brand-new user.
  final bool receivedWallets;
  const SyncResult({this.changed = false, this.receivedWallets = false});
}

/// Brings one account's database and its cloud copy up to date. It downloads
/// first, then uploads what changed here; when both changed the same record,
/// the newer edit wins. Receipt and card photos stay on the phone.
class SyncEngine {
  SyncEngine(this.db, this.remote);
  final Database db;
  final RemoteStore remote;

  /// What is synced, in order: wallets first, as transactions point at them.
  static const columns = {
    'wallets': [
      'name', 'type', 'color', 'icon', 'startingBalance', 'createdAt', //
      'bank', 'design',
    ],
    'transactions': [
      'title', 'category', 'amount', 'date', 'isScanned', 'note', //
      'account', 'paymentMethod',
    ],
    'budgets': ['category', 'monthlyLimit', 'month'],
    'goals': [
      'name', 'target', 'saved', 'deadline', 'startDate', 'endDate', 'design', //
    ],
    'loans': [
      'name', 'provider', 'installmentAmount', 'totalInstallments', //
      'paidInstallments', 'nextDueDate', 'dueDay', 'reminderDays', 'note',
      'createdAt',
    ],
    'user_profile': ['name', 'monthlyIncome', 'currency'],
  };

  /// Records that belong to a wallet. In the cloud they name it by uuid, as
  /// the number differs from phone to phone.
  static const _inWallet = {'transactions', 'budgets', 'loans'};

  static const _batch = 400; // Firestore takes at most 500 writes at once

  Future<SyncResult> run() async {
    var changed = false;
    var receivedWallets = false;
    final receipts = <String>[];

    for (final table in columns.keys) {
      final state = await db.query('sync_state',
          where: 'tableName = ?', whereArgs: [table]);
      final cursor = state.isEmpty ? null : state.first['cursor'] as String;
      final news = await remote.changesSince(table, cursor);
      final hasLive = news.records.values.any((r) => r['deleted'] != true);
      if (table == 'wallets') receivedWallets = hasLive;

      await db.transaction((txn) async {
        if (table == 'wallets' && cursor == null && hasLive) {
          if (await _dropStarterWallet(txn, news.records)) changed = true;
        }
        for (final e in news.records.entries) {
          if (await _apply(txn, table, e.key, e.value, receipts)) {
            changed = true;
          }
        }
        if (news.cursor != null) {
          await txn.insert(
              'sync_state', {'tableName': table, 'cursor': news.cursor},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });
    }

    // A wallet deleted elsewhere may still hold entries added on this phone.
    final moved = await db.rawUpdate(
        'UPDATE transactions SET wallet_id = (SELECT MIN(id) FROM wallets) '
        'WHERE wallet_id IS NOT NULL '
        'AND wallet_id NOT IN (SELECT id FROM wallets)');
    if (moved > 0) changed = true;

    for (final path in receipts) {
      await ReceiptStorage.delete(path);
    }
    for (final table in columns.keys) {
      await _upload(table);
    }
    return SyncResult(changed: changed, receivedWallets: receivedWallets);
  }

  /// A new phone starts with an empty "Cash" wallet of its own. When the user's
  /// wallets arrive from the cloud, that placeholder would only be a duplicate.
  Future<bool> _dropStarterWallet(
      Transaction txn, Map<String, Object?> incoming) async {
    final used = await txn.rawQuery('SELECT 1 FROM transactions LIMIT 1');
    final budgets = await txn.rawQuery('SELECT 1 FROM budgets LIMIT 1');
    if (used.isNotEmpty || budgets.isNotEmpty) return false;

    var dropped = false;
    for (final w in await txn.query('wallets',
        where: "name = 'Cash' AND type = 'cash' AND startingBalance = 0 "
            'AND id NOT IN (SELECT wallet_id FROM loans '
            'WHERE wallet_id IS NOT NULL)')) {
      final uuid = w['uuid'] as String;
      if (incoming.containsKey(uuid)) continue; // it is the cloud's own
      await txn.delete('wallets', where: 'uuid = ?', whereArgs: [uuid]);
      await _forget(txn, 'wallets', uuid, deletion: true);
      dropped = true;
    }
    return dropped;
  }

  /// Takes one record from the cloud, unless this phone has something newer.
  Future<bool> _apply(Transaction txn, String table, String uuid,
      Map<String, Object?> data, List<String> receipts) async {
    final theirs = data['updatedAt'] as String?;
    if (theirs == null) return false;
    final rows = await txn.query(table, where: 'uuid = ?', whereArgs: [uuid]);
    final mine = rows.isEmpty ? null : rows.first;

    if (data['deleted'] == true) {
      if (mine == null) return false;
      if ((mine['updatedAt'] as String).compareTo(theirs) > 0) return false;
      if (table == 'wallets') {
        await txn.delete('budgets',
            where: 'wallet_id = ?', whereArgs: [mine['id']]);
      }
      final receipt = mine['receiptPath'] as String?;
      if (receipt != null) receipts.add(receipt);
      await txn.delete(table, where: 'uuid = ?', whereArgs: [uuid]);
      await _forget(txn, table, uuid);
      return true;
    }

    if (mine == null) {
      final gone = await txn.query('sync_deletions',
          where: 'tableName = ? AND uuid = ?', whereArgs: [table, uuid]);
      if (gone.isNotEmpty &&
          (gone.first['deletedAt'] as String).compareTo(theirs) >= 0) {
        return false; // deleted here after their edit
      }
    } else if ((mine['updatedAt'] as String).compareTo(theirs) >= 0) {
      return false;
    }

    final values = <String, Object?>{
      for (final c in columns[table]!) c: data[c],
      'uuid': uuid,
      'updatedAt': theirs,
    };
    if (_inWallet.contains(table)) {
      final wallet = data['walletUuid'] == null
          ? const <Map<String, Object?>>[]
          : await txn.query('wallets',
              where: 'uuid = ?', whereArgs: [data['walletUuid']]);
      values['wallet_id'] = wallet.isNotEmpty
          ? wallet.first['id']
          : data['walletUuid'] == null
              ? null
              : Sqflite.firstIntValue(
                  await txn.rawQuery('SELECT MIN(id) FROM wallets'));
    }

    if (mine == null) {
      await txn.insert(table, values);
    } else {
      await txn.update(table, values, where: 'uuid = ?', whereArgs: [uuid]);
    }
    await _forget(txn, table, uuid, deletion: true);
    if (table == 'budgets') await _keepNewestBudget(txn, values);
    return true;
  }

  /// Two phones can each set a budget for the same category and month. The
  /// newer one stays; deleting the other is uploaded like any deletion.
  Future<void> _keepNewestBudget(
      Transaction txn, Map<String, Object?> budget) async {
    final key = [budget['category'], budget['month'], budget['wallet_id']];
    if (key.contains(null)) return;
    final same = await txn.query('budgets',
        where: 'category = ? AND month = ? AND wallet_id = ?',
        whereArgs: key,
        orderBy: 'updatedAt DESC, uuid DESC');
    for (final older in same.skip(1)) {
      await txn
          .delete('budgets', where: 'uuid = ?', whereArgs: [older['uuid']]);
    }
  }

  /// Nothing to upload for this record: it is as the cloud has it.
  Future<void> _forget(Transaction txn, String table, String uuid,
      {bool deletion = false}) async {
    const where = 'tableName = ? AND uuid = ?';
    await txn.delete('sync_pending', where: where, whereArgs: [table, uuid]);
    if (deletion) {
      await txn
          .delete('sync_deletions', where: where, whereArgs: [table, uuid]);
    }
  }

  Future<void> _upload(String table) async {
    final pending = await db
        .query('sync_pending', where: 'tableName = ?', whereArgs: [table]);

    for (var i = 0; i < pending.length; i += _batch) {
      final records = <String, Map<String, Object?>>{};
      for (final p in pending.skip(i).take(_batch)) {
        final uuid = p['uuid'] as String;
        final record = await _read(table, uuid);
        if (record != null) records[uuid] = record;
      }
      if (records.isEmpty) continue;
      await remote.upload(table, records);

      // Keep a record on the list if it changed again during the upload.
      for (final e in records.entries) {
        final same = e.value['deleted'] == true
            ? 'NOT EXISTS (SELECT 1 FROM $table WHERE uuid = ?)'
            : 'EXISTS (SELECT 1 FROM $table WHERE uuid = ? AND updatedAt = ?)';
        await db.delete('sync_pending',
            where: 'tableName = ? AND uuid = ? AND $same',
            whereArgs: [
              table,
              e.key,
              e.key,
              if (e.value['deleted'] != true) e.value['updatedAt'],
            ]);
      }
    }
  }

  /// A record as it goes to the cloud, or the note that it was deleted.
  Future<Map<String, Object?>?> _read(String table, String uuid) async {
    final rows = await db.query(table, where: 'uuid = ?', whereArgs: [uuid]);
    if (rows.isEmpty) {
      final gone = await db.query('sync_deletions',
          where: 'tableName = ? AND uuid = ?', whereArgs: [table, uuid]);
      if (gone.isEmpty) return null;
      return {'deleted': true, 'updatedAt': gone.first['deletedAt']};
    }
    final row = rows.first;
    final record = <String, Object?>{
      for (final c in columns[table]!) c: row[c],
      'updatedAt': row['updatedAt'],
      'deleted': false,
    };
    if (_inWallet.contains(table)) {
      final wallet = await db.query('wallets',
          columns: ['uuid'], where: 'id = ?', whereArgs: [row['wallet_id']]);
      record['walletUuid'] = wallet.isEmpty ? null : wallet.first['uuid'];
    }
    return record;
  }
}
