import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

Color get _barColor => AppColors.surface;
Color get _activeColor => AppColors.accent;
Color get _pageBackground => AppColors.bg;

class BarItem {
  final IconData icon;
  final String label;
  const BarItem(this.icon, this.label);
}

/// Dark rounded bottom bar with a raised round "+" in the middle.
///
/// [items] are the tabs, split around the button: the first [leftCount] go on
/// the left, the rest on the right. [onTap] gets the index into [items].
class AppBottomBar extends StatelessWidget {
  final List<BarItem> items;
  final int leftCount;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  const AppBottomBar({
    super.key,
    required this.items,
    required this.leftCount,
    required this.currentIndex,
    required this.onTap,
    required this.onAdd,
  });

  static const double _barHeight = 62;
  static const double _lift = 22; // how far the + rises above the bar
  static const double _buttonSize = 58;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return SizedBox(
      height: _lift + _barHeight + bottomInset,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // The dark bar.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: _barHeight + bottomInset,
            child: Container(
              padding: EdgeInsets.only(bottom: bottomInset),
              decoration: BoxDecoration(
                color: _barColor,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(26)),
                // A hairline neon edge along the top, plus a soft glow upward.
                border: Border(
                  top: BorderSide(
                      color: AppColors.accent.withValues(alpha: 0.35)),
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.10),
                    blurRadius: 24,
                    offset: const Offset(0, -6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(child: _group(0, leftCount)),
                  // Room for the + so the tabs never sit under it.
                  const SizedBox(width: _buttonSize + 6),
                  Expanded(child: _group(leftCount, items.length)),
                ],
              ),
            ),
          ),
          // The + button, centred and raised.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(child: _addButton()),
          ),
        ],
      ),
    );
  }

  Widget _group(int from, int to) {
    return Row(
      children: [
        for (var i = from; i < to; i++) Expanded(child: _tab(i)),
      ],
    );
  }

  Widget _tab(int i) {
    final item = items[i];
    final selected = i == currentIndex;
    final color = selected ? _activeColor : AppColors.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onTap(i),
        child: SizedBox(
          height: _barHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.icon,
                color: color,
                size: 24,
                // The active tab glows.
                shadows: selected
                    ? [
                        Shadow(
                          color: AppColors.accent.withValues(alpha: 0.7),
                          blurRadius: 14,
                        )
                      ]
                    : null,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addButton() {
    return Semantics(
      button: true,
      label: 'Add',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Add',
        child: Container(
          width: _buttonSize,
          height: _buttonSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: AppColors.gradient,
            // A ring in the page colour makes the button look cut into the bar.
            border: Border.all(color: _pageBackground, width: 4),
            boxShadow: AppColors.glow(AppColors.accent, 0.55),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onAdd,
              child: Center(
                child: Icon(Icons.add, color: AppColors.onAccent, size: 30),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
