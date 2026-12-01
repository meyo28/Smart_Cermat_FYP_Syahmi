import 'package:flutter/material.dart';

const _barColor = Color(0xFF161618);
const _brand = Color(0xFF00796B);
const _activeColor = Color(0xFF4DB6AC); // lighter teal, readable on dark
const _pageBackground = Color(0xFFF8F9FA);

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
              decoration: const BoxDecoration(
                color: _barColor,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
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
    final color = selected ? _activeColor : Colors.white60;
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
              Icon(item.icon, color: color, size: 24),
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
        child: Material(
          color: _brand,
          shape: const CircleBorder(
            // A ring in the page colour makes the button look cut into the bar.
            side: BorderSide(color: _pageBackground, width: 4),
          ),
          elevation: 3,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onAdd,
            child: const SizedBox(
              width: _buttonSize,
              height: _buttonSize,
              child: Icon(Icons.add, color: Colors.white, size: 30),
            ),
          ),
        ),
      ),
    );
  }
}
