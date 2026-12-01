import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Keeps profile photos in the app's own storage (`<documents>/profile_photos/`),
/// so the photo still shows if the original is deleted from the gallery.
class ProfilePhotoStorage {
  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'profile_photos'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Copies [image] into profile photo storage and returns the saved path, or
  /// null if the copy failed. Every photo gets a new file name, so a changed
  /// photo is never shown from an old cached copy.
  static Future<String?> save(File image) async {
    try {
      final dir = await _dir();
      final ext = p.extension(image.path).isEmpty ? '.jpg' : p.extension(image.path);
      final dest = p.join(
          dir.path, 'profile_${DateTime.now().millisecondsSinceEpoch}$ext');
      await image.copy(dest);
      return dest;
    } catch (e) {
      debugPrint('Profile photo save failed: $e');
      return null;
    }
  }

  /// Deletes a saved photo. Safe to call with null or a missing file.
  static Future<void> delete(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('Profile photo delete failed: $e');
    }
  }
}
