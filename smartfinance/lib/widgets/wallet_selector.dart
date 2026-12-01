import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:provider/provider.dart';
import '../models/wallet_state.dart';    
import '../models/category_data.dart';   
class WalletSelector extends StatelessWidget {
  const WalletSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    final wallets = ws.wallets;

    if (wallets.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _chip(
            context,
            label: 'All',
            icon: Icons.public,
            selected: ws.isAllSelected,
            onTap: () => ws.select(null),
            color: const Color(0xFF607D8B),
          ),
          ...wallets.map((w) {
            final id = w['id'] as int;
            final color = Color((w['color'] as int?) ?? 0xFF00796B);
            return _chip(
              context,
              label: w['name'] as String,
              icon: walletIcon(w['type'] as String?),
              selected: ws.activeWalletId == id,
              onTap: () => ws.select(id),
              color: color,
            );
          }),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required Color color,
  }) {
    // Readable text on whatever colour the wallet is: dark on bright (yellow),
    // white on dark.
    final onColor =
        color.computeLuminance() > 0.5 ? AppColors.onAccent : Colors.white;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color : AppColors.surfaceHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: selected ? onColor : color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? onColor : color,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}