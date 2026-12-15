import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/services/auth_service.dart';
import 'package:smartfinance/services/cloud_account.dart';
import 'package:smartfinance/services/google_auth.dart';
import 'package:smartfinance/services/sync_engine.dart';
import 'test_db_setup.dart';

void main() {
  useTemporaryDatabases();
  final auth = AuthService();
  final db = DatabaseHelper();
  late _FakeCloud cloud;
  late _FakeGoogle google;

  setUp(() {
    cloud = _FakeCloud();
    google = _FakeGoogle(GoogleUser(
        id: uniqueUser('g'), email: 'a@gmail.com', idToken: 'token'));
    auth.cloudAccount = cloud;
    auth.google = google;
  });
  tearDown(auth.logout);

  test('Google sign-in also signs in to the cloud, logout signs out', () async {
    expect(await auth.signInWithGoogle(), isNull);
    expect(cloud.calls, ['signIn token']);
    await auth.logout();
    expect(cloud.calls.last, 'signOut');
  });

  test('a cloud failure does not stop the sign-in', () async {
    cloud.fails = true;
    expect(await auth.signInWithGoogle(), isNull);
    expect(await auth.currentUsername(), isNotNull);
  });

  test('without Firebase the cloud is left alone', () async {
    cloud.available = false;
    expect(await auth.signInWithGoogle(), isNull);
    expect(await auth.deleteAccount(), isNull);
    expect(cloud.calls, isEmpty);
  });

  test('deleting the account removes the cloud sign-in', () async {
    await auth.signInWithGoogle();
    expect(await auth.deleteAccount(), isNull);
    expect(cloud.calls, contains('delete token'));
  });

  test('if the cloud sign-in cannot be removed, nothing is deleted', () async {
    await auth.signInWithGoogle();
    final user = (await auth.currentUsername())!;
    cloud.fails = true;
    expect(await auth.deleteAccount(), contains('cloud account'));
    expect(await db.getUserByUsername(user), isNotNull);
    expect(await auth.currentUsername(), user);
  });
}

class _FakeCloud implements CloudAccount {
  @override
  bool available = true;
  bool fails = false;
  final calls = <String>[];

  Future<void> _call(String name) async {
    if (fails) throw Exception('offline');
    calls.add(name);
  }

  @override
  Future<void> signIn(String idToken) => _call('signIn $idToken');
  @override
  Future<void> signOut() => _call('signOut');
  @override
  Future<void> delete(String idToken) => _call('delete $idToken');
  @override
  RemoteStore? storeFor(String googleId) => null;
}

class _FakeGoogle implements GoogleAuth {
  _FakeGoogle(this.user);
  final GoogleUser user;
  @override
  bool get available => true;
  @override
  Future<GoogleUser> signIn() async => user;
  @override
  Future<void> signOut() async {}
}
