import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../widgets/wallet_card.dart';
import '../theme/app_theme.dart';

class GoalPage extends StatefulWidget {
  const GoalPage({super.key});
  @override
  State<GoalPage> createState() => _GoalPageState();
}

class _GoalPageState extends State<GoalPage> {
  List<Map<String, dynamic>> _goals = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final g = await DatabaseHelper().getGoals();
    if (!mounted) return;
    setState(() {
      _goals = g;
      _loading = false;
    });
  }

  Future<void> _addOrEdit([Map<String, dynamic>? existing]) async {
    final nameCtrl = TextEditingController(text: existing?['name'] ?? '');
    final targetCtrl = TextEditingController(
        text: existing != null
            ? (existing['target'] as num).toStringAsFixed(2)
            : '');
    final startCtrl = TextEditingController(
        text: existing?['startDate'] ??
            DateTime.now().toIso8601String().split('T')[0]);
    final endCtrl = TextEditingController(
        text: existing?['endDate'] ??
            DateTime.now()
                .add(const Duration(days: 90))
                .toIso8601String()
                .split('T')[0]);

    String design = (existing?['design'] as String?) ?? 'brand';
    String? imagePath = existing?['imagePath'] as String?;

    await showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setD) => AlertDialog(
          title: Text(existing == null ? 'New Savings Goal' : 'Edit Goal'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Goal Title (e.g. New Laptop)',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                      controller: targetCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                          labelText: 'Target Amount (RM)',
                          border: OutlineInputBorder())),
                  const SizedBox(height: 12),
                  TextField(
                    controller: startCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Start Date (YYYY-MM-DD)',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: endCtrl,
                    decoration: const InputDecoration(
                        labelText: 'End Date (YYYY-MM-DD)',
                        border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  CardDesignPicker(
                    designKey: design,
                    imagePath: imagePath,
                    onSelectDesign: (k) => setD(() => design = k),
                    onPickImage: () async {
                      try {
                        final path = await pickCardImage();
                        if (path != null) {
                          setD(() {
                            imagePath = path;
                            design = 'custom';
                          });
                        }
                      } catch (_) {
                        // Gallery unavailable; keep the current design.
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                final target = double.tryParse(targetCtrl.text) ?? 0;
                if (nameCtrl.text.isEmpty || target <= 0) return;
                final data = <String, dynamic>{
                  'name': nameCtrl.text.trim(),
                  'target': target,
                  'saved': existing != null
                      ? (existing['saved'] as num).toDouble()
                      : 0.0,
                  'startDate': startCtrl.text,
                  'endDate': endCtrl.text,
                  'deadline': endCtrl.text,
                  'design': design,
                  'imagePath': design == 'custom' ? imagePath : null,
                };
                if (existing == null) {
                  await DatabaseHelper().insertGoal(data);
                } else {
                  await DatabaseHelper()
                      .updateGoal(existing['id'] as int, data);
                }
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) _load();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _depositToGoal(Map<String, dynamic> goal) async {
    final amtCtrl = TextEditingController();

    // Capture the messenger ONCE, before any await.
    final messenger = ScaffoldMessenger.of(context);

    await showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Deposit to ${goal['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'This amount will be deducted from your available Wallet balance.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 10),
            TextField(
              controller: amtCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'Amount (RM)', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              final deposit = double.tryParse(amtCtrl.text) ?? 0.0;
              if (deposit <= 0) return;

              // Resolve the wallet to deduct from:
              // 1. If a specific wallet is active, use that.
              // 2. Otherwise fall back to the first wallet in the list.
              final ws = context.read<WalletState>();
              int? walletId = ws.activeWalletId;
              if (walletId == null) {
                final wallets = await DatabaseHelper().getWallets();
                walletId = wallets.isNotEmpty ? wallets.first['id'] as int : null;
              }
              if (walletId == null) {
                messenger.showSnackBar(const SnackBar(
                    content: Text('No wallet available to deduct from.')));
                return;
              }

              final newSaved = ((goal['saved'] as num).toDouble()) + deposit;
              await DatabaseHelper()
                  .updateGoal(goal['id'] as int, {'saved': newSaved});

              await DatabaseHelper().insertTransaction({
                'title': 'Savings Reserve: ${goal['name']}',
                'category': 'Savings',
                'amount': -deposit,
                'date': DateTime.now().toIso8601String(),
                'isScanned': 0,
                'note': 'Automated goal deposit',
                'account': 'Savings Vault',
                'wallet_id': walletId,
              });

              if (dialogCtx.mounted) Navigator.pop(dialogCtx);

              messenger.showSnackBar(SnackBar(
                  content: Text(
                      'Deposited RM ${deposit.toStringAsFixed(2)} to ${goal['name']}!')));

              if (mounted) _load();
            },
            child: const Text('Deposit'),
          )
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: const Text('Savings Goals'),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _goals.isEmpty
              ? const Center(child: Text('No goals yet. Tap + to set one up.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
                  itemCount: _goals.length,
                  itemBuilder: (context, i) {
                    final g = _goals[i];
                    final target = (g['target'] as num).toDouble();
                    final saved = (g['saved'] as num).toDouble();
                    final pct =
                        target == 0 ? 0.0 : (saved / target).clamp(0.0, 1.0);
                    final start = g['startDate'] ?? 'N/A';
                    final end = g['endDate'] ?? 'N/A';
                    final design = (g['design'] as String?) ?? 'brand';
                    final image = g['imagePath'] as String?;
                    final fg = WalletCardView.fgFor(design, image);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: WalletCardView(
                        title: g['name'] as String,
                        subtitle: 'Saving from $start to $end',
                        bigText: 'RM ${saved.toStringAsFixed(2)}',
                        icon: Icons.savings,
                        designKey: design,
                        imagePath: image,
                        height: 220,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                                icon: Icon(Icons.edit, color: fg, size: 20),
                                onPressed: () => _addOrEdit(g)),
                            IconButton(
                                icon: Icon(Icons.delete_outline,
                                    color: fg, size: 20),
                                onPressed: () async {
                                  await DatabaseHelper()
                                      .deleteGoal(g['id'] as int);
                                  _load();
                                }),
                          ],
                        ),
                        footer: Column(
                          children: [
                            LinearProgressIndicator(
                              value: pct,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(4),
                              backgroundColor: fg.withValues(alpha: 0.25),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                  AppColors.warning),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Text(
                                    'of RM ${target.toStringAsFixed(2)} (${(pct * 100).toStringAsFixed(0)}%)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: fg,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.warning,
                                    foregroundColor: AppColors.onAccent,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                  ),
                                  onPressed: () => _depositToGoal(g),
                                  icon: const Icon(Icons.add_card, size: 14),
                                  label: const Text('Deposit',
                                      style: TextStyle(fontSize: 12)),
                                )
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addOrEdit(),
        backgroundColor: AppColors.accent,
        child: const Icon(Icons.add, color: AppColors.onAccent),
      ),
    );
  }
}