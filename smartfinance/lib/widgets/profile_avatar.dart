import 'dart:io';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// The user's round profile picture, or a person icon when there is none (or
/// the saved file has gone missing).
class ProfileAvatar extends StatelessWidget {
  final String? photoPath;
  final double radius;
  /// Defaults to the theme's soft accent / accent when not given.
  final Color? backgroundColor;
  final Color? iconColor;

  const ProfileAvatar({
    super.key,
    required this.photoPath,
    required this.radius,
    this.backgroundColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final path = photoPath;
    final file = (path == null || path.isEmpty) ? null : File(path);
    final hasPhoto = file != null && file.existsSync();

    ImageProvider? image;
    if (hasPhoto) {
      // Decode at the size it is shown, not at full camera resolution.
      final px = (radius * 2 * MediaQuery.devicePixelRatioOf(context)).ceil();
      image = ResizeImage(FileImage(file), width: px);
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor ?? AppColors.accentSoft,
      foregroundImage: image,
      // If the file cannot be decoded, the icon underneath stays visible.
      onForegroundImageError: image == null ? null : (_, _) {},
      child: Icon(Icons.person,
          size: radius * 1.1, color: iconColor ?? AppColors.accent),
    );
  }
}
