import 'package:cloud_firestore/cloud_firestore.dart';
import 'sync_engine.dart';

/// One user's records in Firestore, at `users/{uid}/{table}/{uuid}`. The
/// security rules in firestore.rules let only that user reach them.
class FirestoreStore implements RemoteStore {
  FirestoreStore(this.uid);
  final String uid;

  static const _timeout = Duration(seconds: 15);
  static const _server = GetOptions(source: Source.server);

  CollectionReference<Map<String, dynamic>> _table(String name) =>
      FirebaseFirestore.instance.collection('users').doc(uid).collection(name);

  // `syncedAt` is the server's clock, so phones with wrong clocks still see
  // each other's changes. The cursor is its exact value.
  @override
  Future<RemoteChanges> changesSince(String table, String? cursor) async {
    Query<Map<String, dynamic>> query = _table(table).orderBy('syncedAt');
    if (cursor != null) {
      final parts = cursor.split('.').map(int.parse).toList();
      query = query.startAfter([Timestamp(parts[0], parts[1])]);
    }
    final docs = (await query.get(_server).timeout(_timeout)).docs;
    final last =
        docs.isEmpty ? null : docs.last.data()['syncedAt'] as Timestamp;
    return RemoteChanges(
      {for (final d in docs) d.id: d.data()},
      last == null ? null : '${last.seconds}.${last.nanoseconds}',
    );
  }

  @override
  Future<void> upload(
      String table, Map<String, Map<String, Object?>> records) async {
    final batch = FirebaseFirestore.instance.batch();
    records.forEach((uuid, data) {
      batch.set(_table(table).doc(uuid),
          {...data, 'syncedAt': FieldValue.serverTimestamp()});
    });
    await batch.commit().timeout(_timeout);
  }

  /// Removes everything this user has in the cloud.
  Future<void> deleteEverything() async {
    for (final table in SyncEngine.columns.keys) {
      while (true) {
        final docs =
            (await _table(table).limit(400).get(_server).timeout(_timeout))
                .docs;
        if (docs.isEmpty) break;
        final batch = FirebaseFirestore.instance.batch();
        for (final d in docs) {
          batch.delete(d.reference);
        }
        await batch.commit().timeout(_timeout);
      }
    }
  }
}
