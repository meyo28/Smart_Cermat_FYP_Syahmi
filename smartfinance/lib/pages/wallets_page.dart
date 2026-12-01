import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/category_data.dart';
import '../models/wallet_state.dart';
import '../widgets/wallet_card.dart';
import 'wallet_editor_page.dart';
import '../theme/app_theme.dart';

class WalletManagerPage extends StatefulWidget {
  const WalletManagerPage({super.key});
  @override
  State<WalletManagerPage> createState() => _WalletManagerPageState();
}

class _WalletManagerPageState extends State<WalletManagerPage> {
  List<Map<String, dynamic>> _wallets = [];
  final Map<int, double> _balances = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = DatabaseHelper();
    final list = await db.getWallets();
    final bals = <int, double>{};
    for (final w in list) {
      bals[w['id'] as int] = await db.getWalletBalance(w['id'] as int);
    }
    if (!mounted) return;
    setState(() {
      _wallets = list;
      _balances
        ..clear()
        ..addAll(bals);
      _loading = false;
    });
  }

  Future<void> _openEditor([Map<String, dynamic>? existing]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => WalletEditorPage(existing: existing)),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _confirmDelete(Map<String, dynamic> w) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete wallet?'),
        content: Text(
            '"${w['name']}" and ALL its transactions will be permanently deleted. '
            'This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (confirmed != true) return;

    final ok = await DatabaseHelper().deleteWallet(w['id'] as int);
    if (!ok) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Cannot delete the last wallet.')));
      return;
    }
    if (!mounted) return;
    await context.read<WalletState>().refreshAfterWalletChange();
    _load();
  }

  String _typeLabel(String? type) => walletTypes
      .firstWhere((t) => t.key == type, orElse: () => walletTypes.last)
      .label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('My Wallets',
              style: TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
              itemCount: _wallets.length,
              itemBuilder: (context, i) {
                final w = _wallets[i];
                final id = w['id'] as int;
                final bal = _balances[id] ?? 0.0;
                final design = (w['design'] as String?) ?? 'obsidian';
                final image = w['imagePath'] as String?;
                final fg = WalletCardView.fgFor(design, image);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: WalletCardView(
                    title: w['name'] as String,
                    subtitle: _typeLabel(w['type'] as String?),
                    bigText: 'RM ${bal.toStringAsFixed(2)}',
                    bankKey: w['bank'] as String?,
                    icon: walletIcon(w['type'] as String?),
                    designKey: design,
                    imagePath: image,
                    height: 170,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(Icons.edit, color: fg, size: 20),
                          onPressed: () => _openEditor(w),
                        ),
                        IconButton(
                          icon: Icon(Icons.delete_outline, color: fg, size: 20),
                          onPressed: () => _confirmDelete(w),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditor(),
        backgroundColor: AppColors.accent,
        child: const Icon(Icons.add, color: AppColors.onAccent),
      ),
    );
  }
}