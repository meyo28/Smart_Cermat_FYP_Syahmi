import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/database_helper.dart';
import 'google_auth.dart';
import 'password_hasher.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  static const _sessionKey = 'finai_logged_in_user';

  /// Google accounts are stored under this prefix plus the Google account id,
  /// so they can never clash with a username someone types.
  static const googlePrefix = 'google:';

  /// Replaced by a fake in tests.
  @visibleForTesting
  GoogleAuth google = PluginGoogleAuth();

  bool get googleAvailable => google.available;

  /// Signs in with Google, creating the local account the first time.
  /// Returns null on success, or an error message.
  Future<String?> signInWithGoogle() async {
    final GoogleUser g;
    try {
      g = await google.signIn();
    } on GoogleSignInCancelled {
      return 'Google sign-in was cancelled.';
    } on GoogleSignInFailed catch (e) {
      return e.message;
    }

    final u = '$googlePrefix${g.id}';
    final db = DatabaseHelper();
    final name = (g.name?.trim().isNotEmpty ?? false) ? g.name!.trim() : g.email;
    final row = await db.getUserByUsername(u);
    if (row == null) {
      await db.insertUser({
        'username': u,
        'passwordHash': '',
        'salt': '',
        'provider': 'google',
        'email': g.email,
        'displayName': name,
        'createdAt': DateTime.now().toIso8601String(),
      });
      // Start the new account with the Google name in its profile.
      await db.useUser(u);
      if (((await db.getProfile())?['name'] as String?)?.trim().isEmpty ?? true) {
        await db.saveProfile({'name': name});
      }
    } else {
      await db.updateUser(u, {'email': g.email, 'displayName': name});
    }

    await _saveSession(u);
    return null;
  }

  /// Returns null on success, or an error message string on failure.
  Future<String?> signUp({
    required String username,
    required String password,
  }) async {
    final u = username.trim();
    if (u.length < 3) return 'Username must be at least 3 characters.';
    if (u.startsWith(googlePrefix)) return 'That username is not allowed.';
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
    if (row['provider'] == 'google') {
      return 'This account uses Google. Tap "Continue with Google".';
    }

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

  /// Deletes the logged-in account and all its data from this phone. A
  /// password account must give its [password]; a Google account confirms by
  /// choosing the same Google account again. Returns null on success, or an
  /// error message.
  Future<String?> deleteAccount({String? password}) async {
    final u = await currentUsername();
    if (u == null) return 'You are not logged in.';
    final row = await DatabaseHelper().getUserByUsername(u);
    if (row == null) return 'No account found for "$u".';

    if (row['provider'] == 'google') {
      try {
        final g = await google.signIn();
        if ('$googlePrefix${g.id}' != u) {
          return 'That is a different Google account. Choose ${row['email'] ?? 'the one you signed in with'}.';
        }
      } on GoogleSignInCancelled {
        return 'Google confirmation was cancelled.';
      } on GoogleSignInFailed catch (e) {
        return e.message;
      }
    } else if (password == null ||
        !await PasswordHasher.verifyAsync(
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
    final u = await currentUsername();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    // So the next person on this phone gets the account picker.
    if (u != null && u.startsWith(googlePrefix)) await google.signOut();
  }

  Future<String?> currentUsername() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_sessionKey);
  }

  /// True if the logged-in account signs in with Google.
  Future<bool> isGoogleAccount() async =>
      (await currentUsername())?.startsWith(googlePrefix) ?? false;

  /// A name to greet the user by when their profile has none: the username,
  /// or for Google accounts the Google name (never the internal id).
  Future<String?> currentDisplayName() async {
    final u = await currentUsername();
    if (u == null || !u.startsWith(googlePrefix)) return u;
    final row = await DatabaseHelper().getUserByUsername(u);
    return (row?['displayName'] as String?) ?? (row?['email'] as String?);
  }

  Future<bool> isLoggedIn() async => (await currentUsername()) != null;

  Future<void> _saveSession(String username) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, username);
  }
}
