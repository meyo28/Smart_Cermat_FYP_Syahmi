import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/database_helper.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  static const _sessionKey = 'finai_logged_in_user';

  /// Returns null on success, or an error message string on failure.
  Future<String?> signUp({
    required String username,
    required String password,
  }) async {
    final u = username.trim();
    if (u.length < 3) return 'Username must be at least 3 characters.';
    if (password.length < 6) return 'Password must be at least 6 characters.';

    if (await DatabaseHelper().usernameExists(u)) {
      return 'That username is already taken.';
    }

    final salt = _generateSalt();
    final hash = _hash(password, salt);

    await DatabaseHelper().insertUser({
      'username': u,
      'passwordHash': hash,
      'salt': salt,
      'createdAt': DateTime.now().toIso8601String(),
    });

    await _saveSession(u);
    return null;
  }

  /// Returns null on success, or an error message string on failure.
  Future<String?> login({
    required String username,
    required String password,
  }) async {
    final u = username.trim();
    final row = await DatabaseHelper().getUserByUsername(u);
    if (row == null) return 'No account found for "$u".';

    final expected = row['passwordHash'] as String;
    final salt = row['salt'] as String;
    final actual = _hash(password, salt);

    if (actual != expected) return 'Incorrect password.';

    await _saveSession(u);
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  Future<String?> currentUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_sessionKey);
  }

  Future<bool> isLoggedIn() async => (await currentUsername()) != null;

  Future<void> _saveSession(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, username);
  }

  String _generateSalt() {
    final now = DateTime.now().microsecondsSinceEpoch.toString();
    final combined = '$now-${DateTime.now().hashCode}';
    return sha256.convert(utf8.encode(combined)).toString().substring(0, 16);
  }

  String _hash(String password, String salt) {
    return sha256.convert(utf8.encode('$password::$salt')).toString();
  }
}