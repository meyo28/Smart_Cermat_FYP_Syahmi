import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/database_helper.dart';
import 'package:smartfinance/services/profile_photo_storage.dart';
import 'package:smartfinance/widgets/profile_avatar.dart';
import 'test_db_setup.dart';

// A valid 1x1 PNG.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

File _photoFile(Directory dir, String name) {
  final f = File('${dir.path}${Platform.pathSeparator}$name');
  f.writeAsBytesSync(_png);
  return f;
}

void main() {
  useTemporaryDatabases();
  final db = DatabaseHelper();
  late Directory photos;

  setUpAll(() {
    photos = Directory.systemTemp.createTempSync('smartcermat_photos_');
  });
  tearDownAll(() {
    try {
      photos.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('saving the profile photo', () {
    test('starts empty, then stores a path', () async {
      await db.useUser(uniqueUser('photo'));
      expect((await db.getProfile())?['photoPath'], isNull);

      final f = _photoFile(photos, 'a.png');
      await db.setProfilePhoto(f.path);
      expect((await db.getProfile())!['photoPath'], f.path);
    });

    test('replacing the photo deletes the old file', () async {
      await db.useUser(uniqueUser('photo'));
      final first = _photoFile(photos, 'first.png');
      final second = _photoFile(photos, 'second.png');

      await db.setProfilePhoto(first.path);
      await db.setProfilePhoto(second.path);

      expect((await db.getProfile())!['photoPath'], second.path);
      expect(first.existsSync(), isFalse, reason: 'old photo should be deleted');
      expect(second.existsSync(), isTrue);
    });

    test('setting the same photo again keeps the file', () async {
      await db.useUser(uniqueUser('photo'));
      final f = _photoFile(photos, 'same.png');
      await db.setProfilePhoto(f.path);
      await db.setProfilePhoto(f.path);
      expect(f.existsSync(), isTrue);
    });

    test('removing the photo clears it and deletes the file', () async {
      await db.useUser(uniqueUser('photo'));
      final f = _photoFile(photos, 'gone.png');
      await db.setProfilePhoto(f.path);

      await db.setProfilePhoto(null);
      expect((await db.getProfile())!['photoPath'], isNull);
      expect(f.existsSync(), isFalse);
    });

    test('saving the name and income does not wipe the photo', () async {
      await db.useUser(uniqueUser('photo'));
      final f = _photoFile(photos, 'keep.png');
      await db.setProfilePhoto(f.path);

      await db.saveProfile(
          {'name': 'Aisyah', 'monthlyIncome': 2500.0, 'currency': 'RM'});

      final p = (await db.getProfile())!;
      expect(p['photoPath'], f.path);
      expect(p['name'], 'Aisyah');
      expect(p['monthlyIncome'], 2500.0);
    });

    test('a photo set after the name keeps the name', () async {
      await db.useUser(uniqueUser('photo'));
      await db.saveProfile({'name': 'Aisyah', 'monthlyIncome': 100.0});
      final f = _photoFile(photos, 'after.png');
      await db.setProfilePhoto(f.path);
      final p = (await db.getProfile())!;
      expect(p['name'], 'Aisyah');
      expect(p['photoPath'], f.path);
    });

    test('each account has its own photo', () async {
      await db.useUser(uniqueUser('photoA'));
      final a = _photoFile(photos, 'acct_a.png');
      await db.setProfilePhoto(a.path);

      await db.useUser(uniqueUser('photoB'));
      expect((await db.getProfile())?['photoPath'], isNull);
    });
  });

  group('ProfilePhotoStorage.delete', () {
    test('is safe with null, empty and missing files', () async {
      await ProfilePhotoStorage.delete(null);
      await ProfilePhotoStorage.delete('');
      await ProfilePhotoStorage.delete('${photos.path}/does_not_exist.png');
    });

    test('deletes an existing file', () async {
      final f = _photoFile(photos, 'del.png');
      await ProfilePhotoStorage.delete(f.path);
      expect(f.existsSync(), isFalse);
    });
  });

  group('ProfileAvatar', () {
    Widget wrap(Widget child) =>
        MaterialApp(home: Scaffold(body: Center(child: child)));

    CircleAvatar avatar(WidgetTester t) =>
        t.widget<CircleAvatar>(find.byType(CircleAvatar));

    testWidgets('no photo shows the person icon', (tester) async {
      await tester.pumpWidget(wrap(const ProfileAvatar(photoPath: null, radius: 30)));
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(avatar(tester).foregroundImage, isNull);
    });

    testWidgets('empty path and missing file fall back to the icon',
        (tester) async {
      await tester.pumpWidget(wrap(const ProfileAvatar(photoPath: '', radius: 30)));
      expect(avatar(tester).foregroundImage, isNull);

      await tester.pumpWidget(wrap(ProfileAvatar(
          photoPath: '${photos.path}/missing.png', radius: 30)));
      expect(avatar(tester).foregroundImage, isNull);
      expect(find.byIcon(Icons.person), findsOneWidget);
    });

    testWidgets('an existing file is shown as the picture', (tester) async {
      final f = _photoFile(photos, 'shown.png');
      await tester.pumpWidget(wrap(ProfileAvatar(photoPath: f.path, radius: 30)));
      expect(avatar(tester).foregroundImage, isNotNull);
    });

    testWidgets('uses the radius it is given', (tester) async {
      await tester.pumpWidget(wrap(const ProfileAvatar(photoPath: null, radius: 44)));
      expect(tester.getSize(find.byType(CircleAvatar)), const Size(88, 88));
    });
  });
}
