import 'package:flutter/foundation.dart';
import '../models/database_helper.dart';
import 'auth_service.dart';
import 'sync_engine.dart';

/// Runs the sync for the logged-in Google account. Listeners are told when
/// something arrived from the cloud.
class SyncService extends ChangeNotifier {
  SyncService._();
  static final instance = SyncService._();

  Future<SyncResult>? _running;
  bool _paused = false;

  bool get available => AuthService().cloudAvailable;

  /// Syncs now, or joins the sync already running. Never throws: when it
  /// cannot sync (offline, password account) the changes simply wait.
  Future<SyncResult> syncNow() {
    if (_paused || !available) return Future.value(const SyncResult());
    return _running ??= _run().whenComplete(() => _running = null);
  }

  /// Stops syncing and waits for the current run, e.g. to delete the account.
  Future<void> pause() async {
    _paused = true;
    await _running;
  }

  void resume() => _paused = false;

  Future<SyncResult> _run() async {
    try {
      final auth = AuthService();
      final user = await auth.currentUsername();
      // Null unless Firebase is signed in as this very Google account, so one
      // person's records can never go into another's cloud.
      final remote = await auth.cloudStore();
      final helper = DatabaseHelper();
      if (remote == null || helper.currentUser != user) {
        return const SyncResult();
      }
      final result = await SyncEngine(await helper.database, remote).run();
      if (result.changed) notifyListeners();
      return result;
    } catch (e) {
      debugPrint('Sync did not finish: $e');
      return const SyncResult();
    }
  }
}
