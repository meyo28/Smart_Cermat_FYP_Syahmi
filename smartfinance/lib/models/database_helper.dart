import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/profile_photo_storage.dart';
import '../services/receipt_storage.dart';
import 'loan.dart';

/// One shared database (`finai.db`) holds the login accounts only.
/// Every account's own data (wallets, transactions, budgets, goals, profile)
/// lives in its own file, `finai_u_<hex of username>.db`, so accounts can
/// never see each other's data.
class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static const String _sharedDbName = 'finai.db';
  static const String _legacyClaimedKey = 'legacy_data_claimed';

  /// Tables whose records are tracked for cloud sync (see [_createV12]).
  static const syncedTables = [
    'wallets',
    'transactions',
    'budgets',
    'goals',
    'loans',
    'user_profile',
  ];

  Database? _authDb; // shared: users table
  Database? _userDb; // current account's data
  String? _userDbName;
  String? _currentUser;

  /// Database holding the login accounts.
  Future<Database> get _auth async {
    _authDb ??= await _openDb(_sharedDbName);
    return _authDb!;
  }

  /// The current account's database (or the shared one before anyone logs in).
  Future<Database> get database async {
    if (_currentUser == null) return _auth;
    final name = _dbNameFor(_currentUser!);
    if (_userDb != null && _userDbName == name) return _userDb!;
    await _userDb?.close();
    _userDb = await _openDb(name);
    _userDbName = name;
    return _userDb!;
  }

  // ---------- PER-ACCOUNT DATABASES ----------
  /// Hex-encoding keeps the file name safe and unique per exact username.
  String _dbNameFor(String user) {
    final hex =
        user.codeUnits.map((c) => c.toRadixString(16).padLeft(4, '0')).join();
    return 'finai_u_$hex.db';
  }

  /// Call after login/sign-up, and when an existing session is restored.
  Future<void> useUser(String username) async {
    final name = _dbNameFor(username);
    if (_currentUser == username && _userDb != null && _userDbName == name) {
      return;
    }
    final dir = await getDatabasesPath();
    final target = join(dir, name);
    if (!await databaseExists(target)) {
      await _claimLegacyData(dir, target);
    }
    _currentUser = username;
    await database; // open it now
  }

  /// Call on logout.
  Future<void> clearUser() async {
    _currentUser = null;
    await _userDb?.close();
    _userDb = null;
    _userDbName = null;
  }

  /// Before accounts had their own files, all data was in `finai.db`.
  /// The first account that logs in after the update inherits a copy of it;
  /// every account after that starts empty.
  Future<void> _claimLegacyData(String dir, String target) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_legacyClaimedKey) ?? false) return;

    final legacy = join(dir, _sharedDbName);
    if (!await databaseExists(legacy)) {
      await prefs.setBool(_legacyClaimedKey, true);
      return;
    }

    // Make sure nothing holds the shared file open while it is copied.
    await _authDb?.close();
    _authDb = null;

    await File(legacy).copy(target);
    await prefs.setBool(_legacyClaimedKey, true);

    // The copy also contains the login table; remove it from the account's file.
    try {
      final copy = await openDatabase(target);
      await copy.delete('users');
      await copy.close();
    } catch (_) {
      // Not critical: the table is simply never read from this file.
    }
  }

  Future<Database> _openDb(String fileName) async {
    final path = join(await getDatabasesPath(), fileName);
    return await openDatabase(
      path,
      version: 14,
      onCreate: (db, version) async {
        await _createV1(db);
        await _createV2(db);
        await _createV3(db);
        await _createV4(db);
        await _createV5(db);
        await _createV6(db);
        await _createV7(db);
        await _createV8(db);
        await _createV9(db);
        await _createV10(db);
        await _createV11(db);
        await _createV12(db);
        await _createV13(db);
        await _createV14(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createV2(db);
        if (oldVersion < 3) await _createV3(db);
        if (oldVersion < 4) await _createV4(db);
        if (oldVersion < 5) await _createV5(db, migrate: true);
        if (oldVersion < 6) await _createV6(db);
        if (oldVersion < 7) await _createV7(db);
        if (oldVersion < 8) await _createV8(db);
        if (oldVersion < 9) await _createV9(db);
        if (oldVersion < 10) await _createV10(db);
        if (oldVersion < 11) await _createV11(db);
        if (oldVersion < 12) await _createV12(db);
        if (oldVersion < 13) await _createV13(db);
        if (oldVersion < 14) await _createV14(db);
      },
    );
  }

  Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT,
        category TEXT,
        amount REAL,
        date TEXT,
        isScanned INTEGER
      )
    ''');
  }

  Future<void> _createV2(Database db) async {
    await _safeAddColumn(db, 'transactions', 'note TEXT');
    await _safeAddColumn(db, 'transactions', 'account TEXT DEFAULT "Default"');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS budgets(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT,
        monthlyLimit REAL,
        month TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS goals(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        target REAL,
        saved REAL,
        deadline TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profile(
        id INTEGER PRIMARY KEY,
        name TEXT,
        monthlyIncome REAL,
        currency TEXT DEFAULT 'RM'
      )
    ''');
  }

  Future<void> _createV3(Database db) async {
    await _safeAddColumn(db, 'goals', 'startDate TEXT');
    await _safeAddColumn(db, 'goals', 'endDate TEXT');
  }

  Future<void> _createV4(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT UNIQUE NOT NULL,
        passwordHash TEXT NOT NULL,
        salt TEXT NOT NULL,
        createdAt TEXT
      )
    ''');
  }

  /// DB v5: Multi-wallet support.
  /// - Creates `wallets` table.
  /// - Adds `wallet_id` to `transactions` and `budgets`.
  /// - Backfills existing `account` text into wallets (when migrating).
  Future<void> _createV5(Database db, {bool migrate = false}) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS wallets(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT DEFAULT 'bank',
        color INTEGER,
        icon TEXT,
        startingBalance REAL DEFAULT 0,
        createdAt TEXT
      )
    ''');

    await _safeAddColumn(db, 'transactions', 'wallet_id INTEGER');
    await _safeAddColumn(db, 'budgets', 'wallet_id INTEGER');

    // Ensure at least one wallet exists
    final existing = await db.query('wallets', limit: 1);
    int defaultWalletId;
    if (existing.isEmpty) {
      defaultWalletId = await db.insert('wallets', {
        'name': 'Cash',
        'type': 'cash',
        'color': 0xFF00796B,
        'icon': 'wallet',
        'startingBalance': 0.0,
        'createdAt': DateTime.now().toIso8601String(),
      });
    } else {
      defaultWalletId = existing.first['id'] as int;
    }

    if (migrate) {
      // Map old `account` strings to distinct wallets, then set wallet_id.
      final rows = await db.rawQuery(
        'SELECT DISTINCT account FROM transactions WHERE wallet_id IS NULL',
      );
      final Map<String, int> accountToWallet = {'Default': defaultWalletId};

      for (final row in rows) {
        final acc = (row['account'] as String?)?.trim();
        if (acc == null || acc.isEmpty) continue;
        if (accountToWallet.containsKey(acc)) continue;

        final id = await db.insert('wallets', {
          'name': acc,
          'type': 'bank',
          'color': 0xFF00796B,
          'icon': 'wallet',
          'startingBalance': 0.0,
          'createdAt': DateTime.now().toIso8601String(),
        });
        accountToWallet[acc] = id;
      }

      for (final entry in accountToWallet.entries) {
        await db.update(
          'transactions',
          {'wallet_id': entry.value},
          where: 'wallet_id IS NULL AND (account = ? OR account IS NULL)',
          whereArgs: [entry.key],
        );
      }

      // Any leftovers (null account) go to default
      await db.update(
        'transactions',
        {'wallet_id': defaultWalletId},
        where: 'wallet_id IS NULL',
      );

      // Assign orphan budgets to default wallet
      await db.update(
        'budgets',
        {'wallet_id': defaultWalletId},
        where: 'wallet_id IS NULL',
      );
    }
  }

  /// DB v6: card design + gallery image for wallets and savings goals.
  Future<void> _createV6(Database db) async {
    await _safeAddColumn(db, 'wallets', 'bank TEXT');
    await _safeAddColumn(db, 'wallets', 'design TEXT');
    await _safeAddColumn(db, 'wallets', 'imagePath TEXT');
    await _safeAddColumn(db, 'goals', 'design TEXT');
    await _safeAddColumn(db, 'goals', 'imagePath TEXT');
  }

  /// DB v7: saved receipt photo for transactions added via Scan Receipt.
  Future<void> _createV7(Database db) async {
    await _safeAddColumn(db, 'transactions', 'receiptPath TEXT');
  }

  /// DB v8: Loans & BNPL tracker.
  Future<void> _createV8(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS loans(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        provider TEXT,
        installmentAmount REAL,
        totalInstallments INTEGER,
        paidInstallments INTEGER DEFAULT 0,
        nextDueDate TEXT,
        dueDay INTEGER,
        reminderDays INTEGER DEFAULT 1,
        wallet_id INTEGER,
        note TEXT,
        createdAt TEXT
      )
    ''');
  }

  /// DB v9: how a transaction was paid (cash, qr, card, transfer). Optional.
  Future<void> _createV9(Database db) async {
    await _safeAddColumn(db, 'transactions', 'paymentMethod TEXT');
  }

  /// DB v10: profile photo (path of a file in the app's own storage).
  Future<void> _createV10(Database db) async {
    await _safeAddColumn(db, 'user_profile', 'photoPath TEXT');
  }

  /// DB v11: "Continue with Google". `provider` is 'password' or 'google';
  /// Google accounts keep the Google email and name for display, and have no
  /// password (empty hash and salt).
  Future<void> _createV11(Database db) async {
    // Only the shared database is sure to have the users table; an account's
    // own file may not, and ALTER TABLE on a missing table would fail the open.
    final hasUsers = (await db.rawQuery(
            "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'users'"))
        .isNotEmpty;
    if (!hasUsers) return;
    await _safeAddColumn(db, 'users', "provider TEXT NOT NULL DEFAULT 'password'");
    await _safeAddColumn(db, 'users', 'email TEXT');
    await _safeAddColumn(db, 'users', 'displayName TEXT');
  }

  /// DB v12: gets records ready for cloud sync. Each record has a `uuid` that
  /// stays unique across phones (the number `id` is only unique on one phone)
  /// and an `updatedAt` time (UTC), and every deletion is noted in
  /// `sync_deletions` so it can be repeated elsewhere. Triggers fill these in,
  /// so no code that writes records has to remember to.
  Future<void> _createV12(Database db) async {
    const now = "strftime('%Y-%m-%dT%H:%M:%fZ', 'now')";
    const newUuid = 'lower(hex(randomblob(16)))';

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_deletions(
        tableName TEXT NOT NULL,
        uuid TEXT NOT NULL,
        deletedAt TEXT NOT NULL,
        PRIMARY KEY(tableName, uuid)
      )
    ''');

    final present = {
      for (final r in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'"))
        r['name'] as String,
    };

    for (final t in syncedTables.where(present.contains)) {
      await _safeAddColumn(db, t, 'uuid TEXT');
      await _safeAddColumn(db, t, 'updatedAt TEXT');
      await db.execute(
          'UPDATE $t SET uuid = $newUuid, updatedAt = $now WHERE uuid IS NULL');
      await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_${t}_uuid ON $t(uuid)');

      // Values that are already given (a record from the cloud) are kept.
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS ${t}_sync_insert AFTER INSERT ON $t
        WHEN NEW.uuid IS NULL OR NEW.updatedAt IS NULL
        BEGIN
          UPDATE $t SET uuid = COALESCE(NEW.uuid, $newUuid),
            updatedAt = COALESCE(NEW.updatedAt, $now)
          WHERE rowid = NEW.rowid;
        END
      ''');
      // `OLD.uuid IS NOT NULL` skips the update made by the insert trigger.
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS ${t}_sync_update AFTER UPDATE ON $t
        WHEN OLD.uuid IS NOT NULL AND NEW.updatedAt IS OLD.updatedAt
        BEGIN
          UPDATE $t SET updatedAt = $now WHERE rowid = NEW.rowid;
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS ${t}_sync_delete AFTER DELETE ON $t
        WHEN OLD.uuid IS NOT NULL
        BEGIN
          INSERT OR REPLACE INTO sync_deletions(tableName, uuid, deletedAt)
          VALUES('$t', OLD.uuid, $now);
        END
      ''');
    }
  }

  /// DB v13: what sync still has to upload (`sync_pending`, filled by
  /// triggers) and how far it has downloaded (`sync_state`).
  Future<void> _createV13(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_pending(
        tableName TEXT NOT NULL,
        uuid TEXT NOT NULL,
        PRIMARY KEY(tableName, uuid)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_state(
        tableName TEXT PRIMARY KEY,
        cursor TEXT NOT NULL
      )
    ''');

    final present = {
      for (final r in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'"))
        r['name'] as String,
    };
    for (final t in syncedTables.where(present.contains)) {
      // Everything already here still has to be uploaded.
      await db.execute('INSERT OR IGNORE INTO sync_pending '
          "SELECT '$t', uuid FROM $t WHERE uuid IS NOT NULL");
      for (final (event, row) in [
        ('insert', 'NEW'),
        ('update', 'NEW'),
        ('delete', 'OLD'),
      ]) {
        await db.execute('''
          CREATE TRIGGER IF NOT EXISTS ${t}_pending_$event
          AFTER ${event.toUpperCase()} ON $t
          WHEN $row.uuid IS NOT NULL
          BEGIN
            INSERT OR IGNORE INTO sync_pending(tableName, uuid)
            VALUES('$t', $row.uuid);
          END
        ''');
      }
    }
    await db.execute('INSERT OR IGNORE INTO sync_pending '
        'SELECT tableName, uuid FROM sync_deletions');
  }

  /// An account has one profile, so every phone must give it the same uuid.
  static const profileUuid = 'profile';

  /// DB v14: the profile gets that fixed uuid.
  Future<void> _createV14(Database db) async {
    final hasProfile = (await db.rawQuery(
            "SELECT 1 FROM sqlite_master WHERE name = 'user_profile'"))
        .isNotEmpty;
    if (!hasProfile) return;
    await db.update('user_profile', {'uuid': profileUuid},
        where: 'id = ?', whereArgs: [1]);
    await db.delete('sync_pending',
        where: 'tableName = ? AND uuid != ?',
        whereArgs: ['user_profile', profileUuid]);
  }

  /// The account whose database is open, if any.
  String? get currentUser => _currentUser;

  Future<void> _safeAddColumn(
      Database db, String table, String columnDef) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    final colName = columnDef.split(' ').first;
    final exists = cols.any((c) => c['name'] == colName);
    if (!exists) {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    }
  }

  // ---------- WALLETS ----------
  Future<int> insertWallet(Map<String, dynamic> wallet) async {
    final db = await database;
    return await db.insert('wallets', {
      ...wallet,
      'createdAt': wallet['createdAt'] ?? DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getWallets() async {
    final db = await database;
    return await db.query('wallets', orderBy: 'id ASC');
  }

  Future<Map<String, dynamic>?> getWallet(int id) async {
    final db = await database;
    final rows = await db.query('wallets', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> updateWallet(int id, Map<String, dynamic> wallet) async {
    final db = await database;
    return await db.update('wallets', wallet, where: 'id = ?', whereArgs: [id]);
  }

  /// Deletes a wallet AND all its transactions/budgets.
  /// Returns false if this is the last wallet (must always keep one).
  Future<bool> deleteWallet(int id) async {
    final db = await database;
    final count = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM wallets')) ??
        0;
    if (count <= 1) return false;

    await db.delete('transactions', where: 'wallet_id = ?', whereArgs: [id]);
    await db.delete('budgets', where: 'wallet_id = ?', whereArgs: [id]);
    await db.delete('wallets', where: 'id = ?', whereArgs: [id]);
    return true;
  }

  Future<double> getWalletBalance(int walletId) async {
    final db = await database;
    final wallet = await getWallet(walletId);
    final starting = (wallet?['startingBalance'] as num?)?.toDouble() ?? 0.0;
    final result = await db.rawQuery(
      'SELECT SUM(amount) as total FROM transactions WHERE wallet_id = ?',
      [walletId],
    );
    final txSum = (result.isNotEmpty && result.first['total'] != null)
        ? (result.first['total'] as num).toDouble()
        : 0.0;
    return starting + txSum;
  }

  // ---------- TRANSACTIONS ----------
  Future<int> insertTransaction(Map<String, dynamic> transaction) async {
    final db = await database;
    return await db.insert('transactions', transaction);
  }

  Future<int> updateTransaction(int id, Map<String, dynamic> tx) async {
    final db = await database;
    return await db.update('transactions', tx, where: 'id = ?', whereArgs: [id]);
  }

  /// Deletes the transaction and its saved receipt photo, if any.
  Future<int> deleteTransaction(int id) async {
    final db = await database;
    final rows = await db.query('transactions',
        columns: ['receiptPath'], where: 'id = ?', whereArgs: [id], limit: 1);
    final n =
        await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
    if (rows.isNotEmpty) {
      await ReceiptStorage.delete(rows.first['receiptPath'] as String?);
    }
    return n;
  }

  Future<bool> hasAnyTransactions() async {
    final db = await database;
    final n = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM transactions')) ??
        0;
    return n > 0;
  }

  /// If [walletId] is null, returns ALL transactions (All view).
  Future<List<Map<String, dynamic>>> getTransactions({int? walletId}) async {
    final db = await database;
    if (walletId == null) {
      return await db.query('transactions', orderBy: 'date DESC');
    }
    return await db.query(
      'transactions',
      where: 'wallet_id = ?',
      whereArgs: [walletId],
      orderBy: 'date DESC',
    );
  }

  /// Transactions with `start <= date < end` (end is exclusive), newest first.
  /// If [walletId] is null, covers all wallets.
  Future<List<Map<String, dynamic>>> getTransactionsInRange(
    DateTime start,
    DateTime end, {
    int? walletId,
  }) async {
    final db = await database;
    final s = start.toIso8601String();
    final e = end.toIso8601String();
    if (walletId == null) {
      return await db.query(
        'transactions',
        where: 'date >= ? AND date < ?',
        whereArgs: [s, e],
        orderBy: 'date DESC',
      );
    }
    return await db.query(
      'transactions',
      where: 'date >= ? AND date < ? AND wallet_id = ?',
      whereArgs: [s, e, walletId],
      orderBy: 'date DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getTransactionsForMonth(
    DateTime month, {
    int? walletId,
  }) {
    return getTransactionsInRange(
      DateTime(month.year, month.month, 1),
      DateTime(month.year, month.month + 1, 1),
      walletId: walletId,
    );
  }

  Future<double> getTotalBalance({int? walletId}) async {
    final db = await database;
    double starting = 0.0;
    if (walletId != null) {
      final w = await getWallet(walletId);
      starting = (w?['startingBalance'] as num?)?.toDouble() ?? 0.0;
    } else {
      final rows = await db.rawQuery('SELECT SUM(startingBalance) as s FROM wallets');
      starting = (rows.isNotEmpty && rows.first['s'] != null)
          ? (rows.first['s'] as num).toDouble()
          : 0.0;
    }

    final result = walletId == null
        ? await db.rawQuery('SELECT SUM(amount) as total FROM transactions')
        : await db.rawQuery(
            'SELECT SUM(amount) as total FROM transactions WHERE wallet_id = ?',
            [walletId],
          );
    final txSum = (result.isNotEmpty && result.first['total'] != null)
        ? (result.first['total'] as num).toDouble()
        : 0.0;
    return starting + txSum;
  }

  // ---------- BUDGETS ----------
  Future<int> upsertBudget(
    String category,
    double limit,
    String month, {
    required int walletId,
  }) async {
    final db = await database;
    final existing = await db.query('budgets',
        where: 'category = ? AND month = ? AND wallet_id = ?',
        whereArgs: [category, month, walletId]);
    if (existing.isEmpty) {
      return await db.insert('budgets', {
        'category': category,
        'monthlyLimit': limit,
        'month': month,
        'wallet_id': walletId,
      });
    } else {
      return await db.update('budgets', {'monthlyLimit': limit},
          where: 'id = ?', whereArgs: [existing.first['id']]);
    }
  }

  /// Budgets for a month. Pass [walletId] to scope to one wallet,
  /// or null for ALL wallets (used by the health score).
  Future<List<Map<String, dynamic>>> getBudgets(
    String month, {
    int? walletId,
  }) async {
    final db = await database;
    if (walletId == null) {
      return await db.query('budgets', where: 'month = ?', whereArgs: [month]);
    }
    return await db.query('budgets',
        where: 'month = ? AND wallet_id = ?', whereArgs: [month, walletId]);
  }

  Future<int> deleteBudget(int id) async {
    final db = await database;
    return await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- GOALS ----------
  Future<int> insertGoal(Map<String, dynamic> goal) async {
    final db = await database;
    return await db.insert('goals', goal);
  }

  Future<List<Map<String, dynamic>>> getGoals() async {
    final db = await database;
    return await db.query('goals', orderBy: 'id DESC');
  }

  Future<int> updateGoal(int id, Map<String, dynamic> goal) async {
    final db = await database;
    return await db.update('goals', goal, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteGoal(int id) async {
    final db = await database;
    return await db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  // ---------- LOANS & BNPL ----------
  Future<int> insertLoan(Loan loan) async {
    final db = await database;
    final map = loan.toMap()..remove('id');
    return await db.insert('loans', {
      ...map,
      'createdAt': DateTime.now().toIso8601String(),
    });
  }

  Future<void> updateLoan(Loan loan) async {
    if (loan.id == null) return;
    final db = await database;
    final map = loan.toMap()..remove('id');
    await db.update('loans', map, where: 'id = ?', whereArgs: [loan.id]);
  }

  Future<void> deleteLoan(int id) async {
    final db = await database;
    await db.delete('loans', where: 'id = ?', whereArgs: [id]);
  }

  /// Unfinished plans first (soonest due date first), finished ones last.
  Future<List<Loan>> getLoans() async {
    final db = await database;
    final rows = await db.query('loans');
    final loans = rows.map(Loan.fromMap).toList();
    loans.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      final ad = a.nextDueDate, bd = b.nextDueDate;
      if (ad == null || bd == null) return (a.id ?? 0).compareTo(b.id ?? 0);
      return ad.compareTo(bd);
    });
    return loans;
  }

  /// Marks one instalment as paid and moves the due date on. With
  /// [recordExpense], also logs the payment as an expense in [walletId]
  /// (BNPL plans use the BNPL category; other financing uses Bills).
  /// Returns the updated plan.
  Future<Loan?> payLoanInstallment(
    int id, {
    bool recordExpense = true,
    int? walletId,
  }) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('loans', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return null;
      final loan = Loan.fromMap(rows.first);
      if (loan.isCompleted) return loan;

      final updated = loan.afterPayment();
      final map = updated.toMap()..remove('id');
      await txn.update('loans', map, where: 'id = ?', whereArgs: [id]);

      if (recordExpense && loan.installmentAmount > 0) {
        await txn.insert('transactions', {
          'title': '${loan.provider}: ${loan.name}',
          'category': loan.isBnpl ? 'BNPL' : 'Bills',
          'amount': -loan.installmentAmount,
          'date': DateTime.now().toIso8601String(),
          'isScanned': 0,
          'note':
              'Instalment ${updated.paidInstallments} of ${loan.totalInstallments}',
          'account': 'Default',
          'wallet_id': walletId ?? loan.walletId,
        });
      }
      return updated;
    });
  }

  /// Best guess at monthly income: the figure saved in Profile, else what came
  /// in this month across all wallets. 0 if neither is known.
  Future<double> getMonthlyIncomeEstimate() async {
    final fromProfile =
        ((await getProfile())?['monthlyIncome'] as num?)?.toDouble() ?? 0;
    if (fromProfile > 0) return fromProfile;
    final month = await getTransactionsForMonth(DateTime.now());
    return month.fold<double>(0, (s, t) {
      final a = (t['amount'] as num).toDouble();
      return a > 0 ? s + a : s;
    });
  }

  // ---------- PROFILE ----------
  Future<Map<String, dynamic>?> getProfile() async {
    final db = await database;
    final rows = await db.query('user_profile', limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> saveProfile(Map<String, dynamic> profile) async {
    final db = await database;
    final existing = await db.query('user_profile', limit: 1);
    if (existing.isEmpty) {
      await db.insert(
          'user_profile', {'id': 1, 'uuid': profileUuid, ...profile});
    } else {
      await db.update('user_profile', profile, where: 'id = ?', whereArgs: [1]);
    }
  }

  /// Sets the profile photo (a file path), or removes it with null. The
  /// previous photo file is deleted so old pictures do not pile up.
  Future<void> setProfilePhoto(String? path) async {
    final old = (await getProfile())?['photoPath'] as String?;
    await saveProfile({'photoPath': path});
    if (old != null && old != path) await ProfilePhotoStorage.delete(old);
  }

  // ---------- USERS (always in the shared database) ----------
  Future<int> insertUser(Map<String, dynamic> user) async {
    final db = await _auth;
    return await db.insert('users', user);
  }

  Future<Map<String, dynamic>?> getUserByUsername(String username) async {
    final db = await _auth;
    final rows = await db.query('users',
        where: 'username = ?', whereArgs: [username], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Replaces a user's stored password hash and salt (used to upgrade old
  /// accounts after a successful login).
  Future<void> updateUserPassword(
      String username, String passwordHash, String salt) async {
    final db = await _auth;
    await db.update(
      'users',
      {'passwordHash': passwordHash, 'salt': salt},
      where: 'username = ?',
      whereArgs: [username],
    );
  }

  /// Updates columns of a login row (e.g. a Google account's email and name).
  Future<void> updateUser(String username, Map<String, dynamic> values) async {
    final db = await _auth;
    await db.update('users', values,
        where: 'username = ?', whereArgs: [username]);
  }

  Future<bool> usernameExists(String username) async {
    final db = await _auth;
    final rows = await db.query('users',
        where: 'username = ?', whereArgs: [username], limit: 1);
    return rows.isNotEmpty;
  }

  /// Deletes [username]'s account for good: its database file (wallets,
  /// transactions, budgets, goals, loans, profile), the receipt and profile
  /// photos saved for it, and finally the login itself. The login goes last,
  /// so if something fails half-way the user can log in and try again.
  Future<void> deleteAccount(String username) async {
    final name = _dbNameFor(username);
    final path = join(await getDatabasesPath(), name);

    if (await databaseExists(path)) {
      final db = (_userDbName == name && _userDb != null)
          ? _userDb!
          : await _openDb(name);
      final receipts = [
        for (final r in await db.query('transactions',
            columns: ['receiptPath'], where: 'receiptPath IS NOT NULL'))
          r['receiptPath'] as String?,
      ];
      final photos = [
        for (final r in await db.query('user_profile', columns: ['photoPath']))
          r['photoPath'] as String?,
      ];

      if (identical(db, _userDb)) {
        await clearUser();
      } else {
        await db.close();
      }
      await deleteDatabase(path);

      for (final p in receipts) {
        await ReceiptStorage.delete(p);
      }
      for (final p in photos) {
        await ProfilePhotoStorage.delete(p);
      }
    }
    if (_currentUser == username) await clearUser();

    final auth = await _auth;
    await auth.delete('users', where: 'username = ?', whereArgs: [username]);
  }
}