import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

/// Lets the user pick the look (Neon Dark, Midnight, Light) and an accent
/// colour. Changes apply straight away and are remembered.
Future<void> showAppearanceSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const AppearanceSheet(),
  );
}

class AppearanceSheet extends StatelessWidget {
  const AppearanceSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeController.instance;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appearance',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Changes apply right away.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            const SizedBox(height: 18),
            _label('Theme'),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final t in ThemeId.values) ...[
                  Expanded(
                    child: _ThemeCard(
                      theme: t,
                      accent: controller.accent,
                      selected: controller.theme == t,
                      onTap: () => controller.select(theme: t),
                    ),
                  ),
                  if (t != ThemeId.values.last) const SizedBox(width: 10),
                ],
              ],
            ),
            const SizedBox(height: 22),
            _label('Accent colour'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [
                for (final a in AccentId.values)
                  _AccentDot(
                    accent: a,
                    // Show the colour as it will look in the chosen theme.
                    color: AppPalette.of(controller.theme, a).accent,
                    onColor: AppPalette.of(controller.theme, a).onAccent,
                    selected: controller.accent == a,
                    onTap: () => controller.select(accent: a),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Text(text,
      style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textMuted));
}

/// A small preview of one look, drawn with that look's own colours.
class _ThemeCard extends StatelessWidget {
  final ThemeId theme;
  final AccentId accent;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeCard({
    required this.theme,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(theme, accent);
    return Semantics(
      button: true,
      selected: selected,
      label: '${theme.label} theme',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              height: 96,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: p.bg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? AppColors.accent : AppColors.border,
                  width: selected ? 2 : 1,
                ),
                boxShadow: selected ? AppColors.glow(AppColors.accent, 0.3) : null,
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.border),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Container(
                            height: 6,
                            width: 26,
                            decoration: BoxDecoration(
                              color: p.text.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 14,
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(7),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: p.surfaceTop,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(theme.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.accent : AppColors.text,
                )),
          ],
        ),
      ),
    );
  }
}

class _AccentDot extends StatelessWidget {
  final AccentId accent;
  final Color color;
  final Color onColor;
  final bool selected;
  final VoidCallback onTap;

  const _AccentDot({
    required this.accent,
    required this.color,
    required this.onColor,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${accent.label} accent',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.text : Colors.transparent,
                  width: 2.5,
                ),
                boxShadow: selected ? AppColors.glow(color, 0.45) : null,
              ),
              child: selected ? Icon(Icons.check, color: onColor, size: 22) : null,
            ),
            const SizedBox(height: 6),
            Text(accent.label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: selected ? AppColors.text : AppColors.textMuted,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                )),
          ],
        ),
      ),
    );
  }
}
