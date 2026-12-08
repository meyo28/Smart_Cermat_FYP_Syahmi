import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/database_helper.dart';
import 'password_hasher.dart';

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

    final salt = PasswordHasher.newSalt();
    final hash = await PasswordHasher.hashAsync(password, salt);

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

    final stored = row['passwordHash'] as String;
    final salt = row['salt'] as String;

    if (!await PasswordHasher.verifyAsync(password, salt, stored)) {
      return 'Incorrect password.';
    }

    // Accounts made before PBKDF2 have a weak hash. Now that we know the
    // password is right, store a strong one. This must never block the login.
    if (PasswordHasher.needsUpgrade(stored)) {
      try {
        final newSalt = PasswordHasher.newSalt();
        final newHash = await PasswordHasher.hashAsync(password, newSalt);
        await DatabaseHelper().updateUserPassword(u, newHash, newSalt);
      } catch (e) {
        debugPrint('Could not upgrade the password hash for "$u": $e');
      }
    }

    await _saveSession(u);
    return null;
  }

  /// Deletes the logged-in account and all its data from this phone, after
  /// checking [password]. Returns null on success, or an error message.
  Future<String?> deleteAccount({required String password}) async {
    final u = await currentUsername();
    if (u == null) return 'You are not logged in.';
    final row = await DatabaseHelper().getUserByUsername(u);
    if (row == null) return 'No account found for "$u".';
    if (!await PasswordHasher.verifyAsync(
        password, row['salt'] as String, row['passwordHash'] as String)) {
      return 'Incorrect password.';
    }

    await DatabaseHelper().deleteAccount(u);
    final prefs = await SharedPreferences.getInstance();
    // The first-wallet-setup flag (see WalletSetup in wallet_editor_page.dart).
    await prefs.remove('wallet_setup_done_$u');
    await logout();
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
}
