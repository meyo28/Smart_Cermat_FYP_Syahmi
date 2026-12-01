import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

const _brand = AppColors.accent;

/// A receipt preview card. Tap it to open [ReceiptViewerPage].
/// Shows a "receipt missing" placeholder if the file no longer exists.
class ReceiptThumbnail extends StatelessWidget {
  final String path;
  final double height;
  final bool scannedByAi;

  const ReceiptThumbnail({
    super.key,
    required this.path,
    this.height = 150,
    this.scannedByAi = false,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    final exists = file.existsSync();

    return GestureDetector(
      onTap: exists
          ? () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ReceiptViewerPage(path: path)),
              )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: !exists
              ? Container(
                  color: AppColors.surfaceHigh,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image_outlined,
                          color: AppColors.textFaint),
                      const SizedBox(height: 4),
                      Text('Receipt image is missing',
                          style:
                              TextStyle(color: AppColors.textMuted, fontSize: 12)),
                    ],
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'receipt:$path',
                      child: Image.file(file,
                          fit: BoxFit.cover, cacheWidth: 800),
                    ),
                    // Bottom fade so the label is readable on any photo.
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.center,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, AppColors.textMuted],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 10,
                      right: 12,
                      child: Row(
                        children: [
                          const Icon(Icons.receipt_long,
                              color: Colors.white, size: 16),
                          const SizedBox(width: 6),
                          const Text('Receipt',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13)),
                          if (scannedByAi) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: _brand,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text('AI scanned',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ],
                          const Spacer(),
                          const Icon(Icons.open_in_full,
                              color: Colors.white, size: 16),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Full-screen, pinch-to-zoom receipt view.
class ReceiptViewerPage extends StatelessWidget {
  final String path;
  const ReceiptViewerPage({super.key, required this.path});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Receipt'),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: Hero(
            tag: 'receipt:$path',
            child: Image.file(File(path), fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
