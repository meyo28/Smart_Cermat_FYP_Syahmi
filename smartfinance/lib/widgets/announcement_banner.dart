import 'package:flutter/material.dart';
import '../models/remote_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';

/// A notice from the admin, shown at the top of Home. The user can close it,
/// and it stays closed. Shows nothing when there is nothing to say.
class AnnouncementBanner extends StatefulWidget {
  /// For tests; the app uses the shared one.
  final Cloud? cloud;
  const AnnouncementBanner({super.key, this.cloud});

  @override
  State<AnnouncementBanner> createState() => _AnnouncementBannerState();
}

class _AnnouncementBannerState extends State<AnnouncementBanner> {
  Announcement? _current;

  Cloud get _cloud => widget.cloud ?? Cloud.instance;

  @override
  void initState() {
    super.initState();
    _cloud.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _cloud.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final a = await _cloud.currentAnnouncement();
    if (mounted) setState(() => _current = a);
  }

  Future<void> _close(Announcement a) async {
    setState(() => _current = null); // disappears at once
    await _cloud.dismissAnnouncement(a.id);
  }

  @override
  Widget build(BuildContext context) {
    final a = _current;
    if (a == null) return const SizedBox.shrink();

    final (color, icon) = switch (a.level) {
      AnnouncementLevel.warning => (AppColors.warning, Icons.warning_amber_rounded),
      AnnouncementLevel.success => (AppColors.success, Icons.check_circle_outline),
      AnnouncementLevel.info => (AppColors.accent2, Icons.campaign_outlined),
    };

    return Semantics(
      container: true,
      label: 'Announcement: ${a.title}. ${a.message}',
      child: Container(
        margin: const EdgeInsets.fromLTRB(4, 0, 4, 14),
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(a.title,
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text(a.message,
                      style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.35)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 18, color: AppColors.textMuted),
              onPressed: () => _close(a),
            ),
          ],
        ),
      ),
    );
  }
}
