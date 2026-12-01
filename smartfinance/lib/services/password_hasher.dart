import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';

/// Password hashing for the local login.
///
/// New passwords use PBKDF2-HMAC-SHA256 with a random salt, stored as
/// `pbkdf2$<iterations>$<hex>`. Accounts made before this existed have a plain
/// 64-character SHA-256 hash; they still log in, and [needsUpgrade] tells the
/// caller to store a new-style hash after a successful login.
class PasswordHasher {
  /// Slower is safer. This is below the current OWASP figure for PBKDF2-SHA256
  /// (600,000) on purpose: Dart's SHA-256 is not native, and 100,000 already
  /// takes a noticeable moment on a phone. It runs off the UI thread.
  static const int iterations = 100000;

  static const _prefix = 'pbkdf2';

  /// 16 random bytes as hex.
  static String newSalt([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(16, (_) => r.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// PBKDF2-HMAC-SHA256 for a 32-byte key (exactly one HMAC block, so only the
  /// first block of the standard algorithm is needed).
  static Uint8List pbkdf2(
      List<int> password, List<int> salt, int iterationCount) {
    final hmac = Hmac(sha256, password);
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterationCount; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    return t;
  }

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// The value to store for [password] with [salt].
  static String hash(String password, String salt, {int? iterationCount}) {
    final n = iterationCount ?? iterations;
    final key = pbkdf2(utf8.encode(password), utf8.encode(salt), n);
    return '$_prefix\$$n\$${_hex(key)}';
  }

  /// The old scheme: one round of SHA-256. Only used to check old accounts.
  static String legacyHash(String password, String salt) =>
      sha256.convert(utf8.encode('$password::$salt')).toString();

  /// True if [stored] is an old-style hash that should be replaced.
  static bool needsUpgrade(String stored) => !stored.startsWith('$_prefix\$');

  /// Checks [password] against a stored hash of either style.
  static bool verify(String password, String salt, String stored) {
    if (needsUpgrade(stored)) {
      return _constantTimeEquals(legacyHash(password, salt), stored);
    }
    final parts = stored.split('\$');
    if (parts.length != 3) return false;
    final n = int.tryParse(parts[1]);
    if (n == null || n < 1) return false;
    return _constantTimeEquals(hash(password, salt, iterationCount: n), stored);
  }

  /// Same result as [hash] but computed on a background isolate, so the
  /// screen does not freeze while it runs.
  static Future<String> hashAsync(String password, String salt) =>
      Isolate.run(() => hash(password, salt));

  static Future<bool> verifyAsync(
          String password, String salt, String stored) =>
      Isolate.run(() => verify(password, salt, stored));

  /// Compares without stopping at the first difference.
  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
