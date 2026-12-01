import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Keeps receipt photos in the app's own storage (`<documents>/receipts/`),
/// so they still show if the original photo is deleted from the gallery.
class ReceiptStorage {
  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'receipts'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Copies [image] into receipt storage and returns the saved path,
  /// or null if the copy failed.
  static Future<String?> save(File image) async {
    try {
      final dir = await _dir();
      final ext = p.extension(image.path).isEmpty
          ? '.jpg'
          : p.extension(image.path);
      final dest = p.join(
          dir.path, 'receipt_${DateTime.now().millisecondsSinceEpoch}$ext');
      await image.copy(dest);
      return dest;
    } catch (e) {
      debugPrint('Receipt save failed: $e');
      return null;
    }
  }

  /// Deletes a saved receipt. Safe to call with null or a missing file.
  static Future<void> delete(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (e) {
      debugPrint('Receipt delete failed: $e');
    }
  }
}
