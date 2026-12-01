import 'dart:convert';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/services/password_hasher.dart';

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

String _pbkdf2Hex(String p, String s, int c) =>
    _hex(PasswordHasher.pbkdf2(utf8.encode(p), utf8.encode(s), c));

void main() {
  group('PBKDF2-HMAC-SHA256 matches published test vectors', () {
    test('1 iteration', () {
      expect(_pbkdf2Hex('password', 'salt', 1),
          '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    });

    test('2 iterations', () {
      expect(_pbkdf2Hex('password', 'salt', 2),
          'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
    });

    test('4096 iterations', () {
      expect(_pbkdf2Hex('password', 'salt', 4096),
          'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a');
    });

    test('RFC 7914: passwd / salt, 1 iteration (first 32 bytes)', () {
      expect(_pbkdf2Hex('passwd', 'salt', 1),
          '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc');
    });
  });

  group('new-style hashes', () {
    test('right password verifies, wrong one does not', () {
      final salt = PasswordHasher.newSalt();
      final stored = PasswordHasher.hash('hunter2!', salt, iterationCount: 50);
      expect(PasswordHasher.verify('hunter2!', salt, stored), isTrue);
      expect(PasswordHasher.verify('hunter3!', salt, stored), isFalse);
      expect(PasswordHasher.verify('', salt, stored), isFalse);
    });

    test('stored format carries the iteration count', () {
      final stored = PasswordHasher.hash('pw', 'abcd', iterationCount: 77);
      expect(stored, startsWith('pbkdf2\$77\$'));
      expect(stored.split('\$').last.length, 64);
      expect(PasswordHasher.needsUpgrade(stored), isFalse);
    });

    test('the same hash is checked with the count it was made with', () {
      final stored = PasswordHasher.hash('pw', 'salt', iterationCount: 10);
      // Even if the default changes later, an old hash still verifies.
      expect(PasswordHasher.verify('pw', 'salt', stored), isTrue);
    });

    test('a different salt gives a different hash', () {
      final a = PasswordHasher.hash('pw', 'salt-a', iterationCount: 20);
      final b = PasswordHasher.hash('pw', 'salt-b', iterationCount: 20);
      expect(a, isNot(b));
      expect(PasswordHasher.verify('pw', 'salt-b', a), isFalse);
    });

    test('damaged stored values never verify or throw', () {
      expect(PasswordHasher.verify('pw', 's', 'pbkdf2\$abc\$def'), isFalse);
      expect(PasswordHasher.verify('pw', 's', 'pbkdf2\$0\$def'), isFalse);
      expect(PasswordHasher.verify('pw', 's', 'pbkdf2\$10'), isFalse);
      expect(PasswordHasher.verify('pw', 's', 'pbkdf2\$'), isFalse);
      expect(PasswordHasher.verify('pw', 's', ''), isFalse);
    });
  });

  group('salts', () {
    test('are 32 hex characters and not repeated', () {
      final salts = List.generate(50, (_) => PasswordHasher.newSalt()).toSet();
      expect(salts.length, 50);
      for (final s in salts) {
        expect(s, matches(RegExp(r'^[0-9a-f]{32}$')));
      }
    });

    test('use the random generator they are given (testable)', () {
      expect(PasswordHasher.newSalt(Random(1)),
          PasswordHasher.newSalt(Random(1)));
    });
  });

  group('old accounts keep working', () {
    // What the app stored before: sha256("$password::$salt") with a 16-char salt.
    const salt = '0123456789abcdef';
    final legacy = PasswordHasher.legacyHash('oldpass', salt);

    test('legacy hash is 64 hex characters and needs an upgrade', () {
      expect(legacy.length, 64);
      expect(PasswordHasher.needsUpgrade(legacy), isTrue);
    });

    test('verifies the right password only', () {
      expect(PasswordHasher.verify('oldpass', salt, legacy), isTrue);
      expect(PasswordHasher.verify('oldpasS', salt, legacy), isFalse);
    });

    test('the legacy format is unchanged (a stored hash must still match)', () {
      // sha256("oldpass::0123456789abcdef"), computed outside Dart (Python).
      // If this ever changes, every existing account would be locked out.
      expect(legacy,
          'b54298fac93e707b5cdc0ccca4ef1c883d5761d15f76717d9da68584896a70fd');
    });
  });

  group('background isolate versions', () {
    test('hashAsync and verifyAsync agree with the plain ones', () async {
      final salt = PasswordHasher.newSalt();
      final stored = await PasswordHasher.hashAsync('pw!', salt);
      expect(stored, startsWith('pbkdf2\$${PasswordHasher.iterations}\$'));
      expect(await PasswordHasher.verifyAsync('pw!', salt, stored), isTrue);
      expect(await PasswordHasher.verifyAsync('nope', salt, stored), isFalse);
    });
  });
}
