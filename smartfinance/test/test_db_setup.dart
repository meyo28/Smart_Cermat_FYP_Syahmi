import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Points sqflite at a throwaway folder on this computer so tests can use the
/// real [DatabaseHelper]. Call once from `main()` of a test file.
void useTemporaryDatabases() {
  late Directory dir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = Directory.systemTemp.createTempSync('smartcermat_test_');
    await databaseFactory.setDatabasesPath(dir.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() {
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {
      // Windows may still hold the files open; the OS cleans the temp folder.
    }
  });
}

int _counter = 0;

/// A username nobody used earlier in this test run, so each test gets its own
/// database file.
String uniqueUser(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_counter++}';
