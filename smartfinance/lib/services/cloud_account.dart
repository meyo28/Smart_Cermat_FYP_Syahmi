import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'firestore_store.dart';
import 'sync_engine.dart';

/// Starts Firebase from android/app/google-services.json. A build without that
/// file, or a platform other than Android, carries on without the cloud.
Future<void> startFirebase() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await Firebase.initializeApp();
    // The app's own database is the offline copy; don't keep a second one.
    FirebaseFirestore.instance.settings =
        const Settings(persistenceEnabled: false);
  } catch (e) {
    debugPrint('Firebase is not set up: $e');
  }
}

/// The user's Firebase sign-in, which cloud sync will use. Kept behind an
/// interface so tests can use a fake.
abstract class CloudAccount {
  /// Whether Firebase is running in this build.
  bool get available;

  /// Signs in to Firebase with the ID token from Google sign-in.
  Future<void> signIn(String idToken);

  Future<void> signOut();

  /// Removes the user's cloud records and Firebase sign-in for good.
  Future<void> delete(String idToken);

  /// The cloud records of the Google account [googleId], or null when Firebase
  /// is not signed in as that account.
  RemoteStore? storeFor(String googleId);
}

class FirebaseCloudAccount implements CloudAccount {
  @override
  bool get available => Firebase.apps.isNotEmpty;

  @override
  Future<void> signIn(String idToken) => FirebaseAuth.instance
      .signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));

  @override
  Future<void> signOut() => FirebaseAuth.instance.signOut();

  @override
  Future<void> delete(String idToken) async {
    // Firebase only deletes a user who has just signed in.
    await signIn(idToken);
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirestoreStore(user.uid).deleteEverything();
    await user.delete();
  }

  @override
  RemoteStore? storeFor(String googleId) {
    final user = FirebaseAuth.instance.currentUser;
    final matches = user?.providerData.any(
            (p) => p.providerId == 'google.com' && p.uid == googleId) ??
        false;
    return matches ? FirestoreStore(user!.uid) : null;
  }
}
