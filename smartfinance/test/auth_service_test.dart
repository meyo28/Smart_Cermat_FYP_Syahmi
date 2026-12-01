import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/services/auth_service.dart';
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
