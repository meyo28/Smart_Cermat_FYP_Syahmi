import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/services/auth_service.dart';
import 'package:smartfinance/services/google_auth.dart';
import 'package:smartfinance/services/password_hasher.dart';
import 'test_db_setup.dart';

void main() {
  useTemporaryDatabases();
  final auth = AuthService();
  final db = DatabaseHelper();

  group('sign up', () {
    test('stores a PBKDF2 hash and a random salt, never the password',
        () async {
      final user = uniqueUser('signup');
      expect(await auth.signUp(username: user, password: 'secret123'), isNull);

      final row = (await db.getUserByUsername(user))!;
      final hash = row['passwordHash'] as String;
      expect(hash, startsWith('pbkdf2\$${PasswordHasher.iterations}\$'));
      expect(hash, isNot(contains('secret123')));
      expect(row['salt'], matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('same password on two accounts gives different salts and hashes',
        () async {
      final a = uniqueUser('twin_a'), b = uniqueUser('twin_b');
      await auth.signUp(username: a, password: 'samepass1');
      await auth.signUp(username: b, password: 'samepass1');
      final ra = (await db.getUserByUsername(a))!;
      final rb = (await db.getUserByUsername(b))!;
      expect(ra['salt'], isNot(rb['salt']));
      expect(ra['passwordHash'], isNot(rb['passwordHash']));
    });

    test('rejects short names and passwords, and taken names', () async {
      expect(await auth.signUp(username: 'ab', password: 'longenough'),
          contains('at least 3'));
      expect(await auth.signUp(username: uniqueUser('x'), password: '12345'),
          contains('at least 6'));

      final user = uniqueUser('dupe');
      await auth.signUp(username: user, password: 'password1');
      expect(await auth.signUp(username: user, password: 'password2'),
          contains('already taken'));
    });

    test('signing up logs the user in', () async {
      final user = uniqueUser('session');
      await auth.signUp(username: user, password: 'password1');
      expect(await auth.currentUsername(), user);
      expect(await auth.isLoggedIn(), isTrue);
      await auth.logout();
      expect(await auth.currentUsername(), isNull);
    });
  });

  group('log in', () {
    test('right password works, wrong password and unknown user do not',
        () async {
      final user = uniqueUser('login');
      await auth.signUp(username: user, password: 'rightpass');
      await auth.logout();

      expect(await auth.login(username: user, password: 'wrongpass'),
          'Incorrect password.');
      expect(await auth.currentUsername(), isNull);

      expect(await auth.login(username: 'nobody_${uniqueUser('n')}', password: 'x'),
          contains('No account found'));

      expect(await auth.login(username: user, password: 'rightpass'), isNull);
      expect(await auth.currentUsername(), user);
    });

    test('a username with spaces around it is trimmed', () async {
      final user = uniqueUser('trim');
      await auth.signUp(username: user, password: 'password1');
      await auth.logout();
      expect(await auth.login(username: '  $user  ', password: 'password1'),
          isNull);
    });

    test('a good login does not change a new-style hash', () async {
      final user = uniqueUser('stable');
      await auth.signUp(username: user, password: 'password1');
      final before = (await db.getUserByUsername(user))!;
      await auth.login(username: user, password: 'password1');
      final after = (await db.getUserByUsername(user))!;
      expect(after['passwordHash'], before['passwordHash']);
      expect(after['salt'], before['salt']);
    });
  });

  group('delete account', () {
    late Directory files;
    setUpAll(() => files = Directory.systemTemp.createTempSync('smartcermat_del_'));
    tearDownAll(() {
      try {
        files.deleteSync(recursive: true);
      } catch (_) {}
    });

    File makeFile(String name) =>
        File('${files.path}${Platform.pathSeparator}$name')..writeAsStringSync('x');

    /// Signs [user] up and gives them a transaction with a receipt photo and
    /// a profile photo.
    Future<(File, File)> userWithData(String user) async {
      await auth.signUp(username: user, password: 'password1');
      await db.useUser(user);
      final receipt = makeFile('receipt_$user.jpg');
      final photo = makeFile('photo_$user.jpg');
      await db.insertTransaction({
        'title': 'Lunch',
        'category': 'Food',
        'amount': -12.5,
        'date': DateTime.now().toIso8601String(),
        'receiptPath': receipt.path,
      });
      await db.setProfilePhoto(photo.path);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('wallet_setup_done_$user', true);
      return (receipt, photo);
    }

    test('a wrong password deletes nothing', () async {
      final user = uniqueUser('keep');
      final (receipt, photo) = await userWithData(user);

      expect(await auth.deleteAccount(password: 'wrongpass'),
          'Incorrect password.');

      expect(await db.getUserByUsername(user), isNotNull);
      expect(await auth.currentUsername(), user);
      expect(await db.hasAnyTransactions(), isTrue);
      expect(receipt.existsSync(), isTrue);
      expect(photo.existsSync(), isTrue);
    });

    test('the right password erases the account, its data and its photos',
        () async {
      final other = uniqueUser('other');
      await userWithData(other);
      final user = uniqueUser('gone');
      final (receipt, photo) = await userWithData(user);

      expect(await auth.deleteAccount(password: 'password1'), isNull);

      expect(await db.getUserByUsername(user), isNull);
      expect(await auth.currentUsername(), isNull);
      expect(receipt.existsSync(), isFalse);
      expect(photo.existsSync(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('wallet_setup_done_$user'), isNull);

      // The name is free again, and a new account with it starts empty.
      expect(await auth.signUp(username: user, password: 'newpass1'), isNull);
      await db.useUser(user);
      expect(await db.hasAnyTransactions(), isFalse);
      expect((await db.getProfile())?['photoPath'], isNull);

      // Other accounts are untouched.
      await db.useUser(other);
      expect(await db.hasAnyTransactions(), isTrue);
      expect(await db.getUserByUsername(other), isNotNull);
    });

    test('needs someone to be logged in', () async {
      await auth.logout();
      expect(await auth.deleteAccount(password: 'whatever'),
          'You are not logged in.');
    });
  });

  group('continue with Google', () {
    late _FakeGoogle google;
    setUp(() {
      google = _FakeGoogle();
      auth.google = google;
    });
    tearDown(() async {
      await auth.logout();
      auth.google = google; // keep the fake; the real plugin needs a phone
    });

    test('first sign-in creates a local account named after the Google user',
        () async {
      google.next = GoogleUser(
          id: uniqueUser('g'), email: 'aina@gmail.com', name: 'Aina Sofea');
      expect(await auth.signInWithGoogle(), isNull);

      final u = await auth.currentUsername();
      expect(u, '${AuthService.googlePrefix}${google.next!.id}');
      expect(await auth.isGoogleAccount(), isTrue);
      expect(await auth.currentDisplayName(), 'Aina Sofea');
      final row = (await db.getUserByUsername(u!))!;
      expect(row['provider'], 'google');
      expect(row['email'], 'aina@gmail.com');
      expect(row['passwordHash'], '');

      await db.useUser(u);
      expect((await db.getProfile())!['name'], 'Aina Sofea');
    });

    test('signing in again opens the same account and keeps its data',
        () async {
      final id = uniqueUser('g');
      google.next = GoogleUser(id: id, email: 'old@gmail.com', name: 'Ali');
      await auth.signInWithGoogle();
      final u = (await auth.currentUsername())!;
      await db.useUser(u);
      await db.insertTransaction({
        'title': 'Kopi',
        'amount': -4.5,
        'date': DateTime.now().toIso8601String(),
      });
      await auth.logout();
      expect(google.signOuts, 1, reason: 'logout forgets the Google account');

      google.next = GoogleUser(id: id, email: 'new@gmail.com', name: 'Ali');
      expect(await auth.signInWithGoogle(), isNull);
      expect(await auth.currentUsername(), u);
      await db.useUser(u);
      expect(await db.hasAnyTransactions(), isTrue);
      expect((await db.getUserByUsername(u))!['email'], 'new@gmail.com');
    });

    test('without a name, the email is used', () async {
      google.next = GoogleUser(id: uniqueUser('g'), email: 'x@gmail.com');
      await auth.signInWithGoogle();
      expect(await auth.currentDisplayName(), 'x@gmail.com');
    });

    test('cancelling or failing does not log anyone in', () async {
      google.error = GoogleSignInCancelled();
      expect(await auth.signInWithGoogle(), 'Google sign-in was cancelled.');
      google.error = const GoogleSignInFailed('No connection.');
      expect(await auth.signInWithGoogle(), 'No connection.');
      expect(await auth.currentUsername(), isNull);
    });

    test('a Google account cannot be opened or claimed with a password',
        () async {
      google.next = GoogleUser(id: uniqueUser('g'), email: 'g@gmail.com');
      await auth.signInWithGoogle();
      final u = (await auth.currentUsername())!;
      await auth.logout();

      expect(await auth.login(username: u, password: ''),
          contains('uses Google'));
      expect(await auth.signUp(username: 'google:123', password: 'password1'),
          'That username is not allowed.');
    });

    test('deleting needs the same Google account', () async {
      final id = uniqueUser('g');
      google.next = GoogleUser(id: id, email: 'me@gmail.com');
      await auth.signInWithGoogle();
      final u = (await auth.currentUsername())!;

      google.next = GoogleUser(id: uniqueUser('other'), email: 'you@gmail.com');
      expect(await auth.deleteAccount(), contains('different Google account'));
      expect(await db.getUserByUsername(u), isNotNull);

      google.error = GoogleSignInCancelled();
      expect(await auth.deleteAccount(), 'Google confirmation was cancelled.');
      expect(await db.getUserByUsername(u), isNotNull);

      google.error = null;
      google.next = GoogleUser(id: id, email: 'me@gmail.com');
      expect(await auth.deleteAccount(), isNull);
      expect(await db.getUserByUsername(u), isNull);
      expect(await auth.currentUsername(), isNull);
    });
  });

  group('accounts made before the PBKDF2 upgrade', () {
    // Exactly what the old app stored.
    Future<String> createLegacyUser(String password) async {
      final user = uniqueUser('legacy');
      const salt = '0123456789abcdef';
      await db.insertUser({
        'username': user,
        'passwordHash': PasswordHasher.legacyHash(password, salt),
        'salt': salt,
        'createdAt': DateTime.now().toIso8601String(),
      });
      return user;
    }

    test('can still log in, and the hash is upgraded behind the scenes',
        () async {
      final user = await createLegacyUser('oldpass1');
      final before = (await db.getUserByUsername(user))!;
      expect(PasswordHasher.needsUpgrade(before['passwordHash'] as String),
          isTrue);

      expect(await auth.login(username: user, password: 'oldpass1'), isNull);

      final after = (await db.getUserByUsername(user))!;
      expect(after['passwordHash'],
          startsWith('pbkdf2\$${PasswordHasher.iterations}\$'));
      expect(after['salt'], isNot(before['salt']));
      expect(after['salt'], matches(RegExp(r'^[0-9a-f]{32}$')));
    });

    test('the same password still works after the upgrade', () async {
      final user = await createLegacyUser('oldpass2');
      await auth.login(username: user, password: 'oldpass2'); // upgrades
      await auth.logout();

      expect(await auth.login(username: user, password: 'oldpass2'), isNull);
      expect(await auth.login(username: user, password: 'oldpass3'),
          'Incorrect password.');
    });

    test('a wrong password does not upgrade or change anything', () async {
      final user = await createLegacyUser('oldpass3');
      final before = (await db.getUserByUsername(user))!;

      expect(await auth.login(username: user, password: 'nope-nope'),
          'Incorrect password.');

      final after = (await db.getUserByUsername(user))!;
      expect(after['passwordHash'], before['passwordHash']);
      expect(after['salt'], before['salt']);
    });
  });
}

/// Stands in for the Google account picker.
class _FakeGoogle implements GoogleAuth {
  GoogleUser? next;
  Exception? error;
  int signOuts = 0;

  @override
  bool get available => true;

  @override
  Future<GoogleUser> signIn() async {
    if (error != null) throw error!;
    return next!;
  }

  @override
  Future<void> signOut() async => signOuts++;
}
