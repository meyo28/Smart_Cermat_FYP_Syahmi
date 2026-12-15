import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// The Web OAuth client ID from Google Cloud Console (APIs & Services >
/// Credentials). It is not a secret. Build with
/// `--dart-define=GOOGLE_SERVER_CLIENT_ID=<id>.apps.googleusercontent.com`;
/// without it the "Continue with Google" button is hidden.
const String googleServerClientId =
    String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// Who signed in with Google.
class GoogleUser {
  final String id; // stable Google account id
  final String email;
  final String? name;
  final String? idToken; // proves the sign-in to Firebase
  const GoogleUser(
      {required this.id, required this.email, this.name, this.idToken});
}

/// The user closed the Google account picker.
class GoogleSignInCancelled implements Exception {}

/// Google sign-in failed; [message] is safe to show to the user.
class GoogleSignInFailed implements Exception {
  final String message;
  const GoogleSignInFailed(this.message);
  @override
  String toString() => message;
}

/// Google sign-in, kept behind an interface so tests can use a fake.
abstract class GoogleAuth {
  /// Whether this build can offer Google sign-in at all.
  bool get available;

  /// Shows the Google account picker. Throws [GoogleSignInCancelled] or
  /// [GoogleSignInFailed].
  Future<GoogleUser> signIn();

  /// Forget the chosen account on this phone, so the picker shows next time.
  Future<void> signOut();
}

/// The real thing, using the google_sign_in plugin (Android Credential Manager).
class PluginGoogleAuth implements GoogleAuth {
  Future<void>? _init;

  @override
  bool get available =>
      googleServerClientId.isNotEmpty &&
      defaultTargetPlatform == TargetPlatform.android &&
      !kIsWeb;

  Future<void> _ready() => _init ??= GoogleSignIn.instance
      .initialize(serverClientId: googleServerClientId);

  @override
  Future<GoogleUser> signIn() async {
    if (!available) {
      throw const GoogleSignInFailed('Google sign-in is not set up in this version.');
    }
    try {
      await _ready();
      final a = await GoogleSignIn.instance.authenticate();
      return GoogleUser(
          id: a.id,
          email: a.email,
          name: a.displayName,
          idToken: a.authentication.idToken);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw GoogleSignInCancelled();
      }
      debugPrint('Google sign-in failed: ${e.code} ${e.description}');
      throw const GoogleSignInFailed(
          "Couldn't sign in with Google. Check your connection and try again.");
    }
  }

  @override
  Future<void> signOut() async {
    if (!available) return;
    try {
      await _ready();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google sign-out failed: $e');
    }
  }
}
