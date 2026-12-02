import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/category_data.dart';
import '../models/wallet_state.dart';
import '../theme/app_theme.dart';

class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  List<Map<String, dynamic>> _budgets = [];
  Map<String, double> _categorySpent = {};
  bool _loading = true;
  int? _lastWalletId;

  String get _monthKey {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ws = context.watch<WalletState>();
    if (_lastWalletId != ws.activeWalletId) {
      _lastWalletId = ws.activeWalletId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = DatabaseHelper();
    final ws = context.read<WalletState>();
    final walletId = ws.activeWalletId;

    // View per-wallet budgets (or ALL budgets when All is selected)
    final b = await db.getBudgets(_monthKey, walletId: walletId);
    final txs = await db.getTransactionsForMonth(DateTime.now(), walletId: walletId);

    final spentMap = <String, double>{};
    for (var tx in txs) {
      final amt = (tx['amount'] as num).toDouble();
      if (amt < 0) {
        final cat = tx['category'] as String;
        spentMap[cat] = (spentMap[cat] ?? 0) + amt.abs();
      }
    }

    if (!mounted) return;
    setState(() {
      _budgets = b;
      _categorySpent = spentMap;
      _loading = false;
    });
  }

  Future<void> _addOrEdit([Map<String, dynamic>? existing]) async {
    final ws = context.read<WalletState>();
    // Budgets are per-wallet. If "All" is active, ask which wallet.
    int? targetWallet = (existing?['wallet_id'] as int?) ?? ws.activeWalletId;
    if (targetWallet == null) {
      final wallets = ws.wallets;
      targetWallet = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Which wallet is this budget for?'),
          children: wallets
              .map((w) => SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, w['id'] as int),
                    child: Text(w['name'] as String),
                  ))
              .toList(),
        ),
      );
      if (targetWallet == null) return;
    }

    // The wallet picker above may have been open for a while.
    if (!mounted) return;
    final wallets = ws.wallets;
    String category = existing?['category'] ?? 'Food';
    final ctrl = TextEditingController(
        text: existing != null
            ? (existing['monthlyLimit'] as num).toStringAsFixed(2)
            : '');

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setD) => AlertDialog(
          title: Text(existing == null ? 'New Budget Limit' : 'Edit Budget Limit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: targetWallet,
                decoration: const InputDecoration(
                    labelText: 'Wallet', border: OutlineInputBorder()),
                items: wallets
                    .map((w) => DropdownMenuItem<int>(
                          value: w['id'] as int,
                          child: Text(w['name'] as String),
                        ))
                    .toList(),
                onChanged: (v) => setD(() => targetWallet = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                    labelText: 'Category', border: OutlineInputBorder()),
                items: expenseCategories
                    .where((c) => c.name != 'Other')
                    .map((c) =>
                        DropdownMenuItem(value: c.name, child: Text(c.name)))
                    .toList(),
                onChanged: (v) => setD(() => category = v!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Monthly Limit (RM)',
                    border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            TextButton(
              onPressed: () async {
                final limit = double.tryParse(ctrl.text) ?? 0;
                if (limit <= 0 || targetWallet == null) return;
                await DatabaseHelper().upsertBudget(
                    category, limit, _monthKey,
                    walletId: targetWallet!);
                if (context.mounted) Navigator.pop(context);
                _load();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WalletState>();
    return Scaffold(
      appBar: AppBar(
          title: Text('Budgets · ${ws.activeWalletName}',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          backgroundColor: Colors.transparent,
          elevation: 0),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _budgets.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                        'No category limits defined for this wallet. Tap + to set a limit.'),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: _budgets.length,
                  itemBuilder: (context, i) {
                    final b = _budgets[i];
                    final cat = b['category'] as String;
                    final limit = (b['monthlyLimit'] as num).toDouble();
                    final spent = _categorySpent[cat] ?? 0.0;
                    final ratio =
                        limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
                    final isOver = spent > limit;
                    final isNear = ratio >= 0.8 && !isOver;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 15),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: isOver
                              ? AppColors.danger
                              : (isNear
                                  ? AppColors.warning
                                  : AppColors.border),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(getCategory(cat).icon,
                                  color: getCategory(cat).color),
                              const SizedBox(width: 10),
                              Text(cat,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16)),
                              const Spacer(),
                              if (isOver)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: AppColors.danger
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Text('EXCEEDED',
                                      style: TextStyle(
                                          color: AppColors.danger,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10)),
                                )
                              else if (isNear)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                      color: AppColors.warning
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Text('NEAR LIMIT',
                                      style: TextStyle(
                                          color: AppColors.warning,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10)),
                                ),
                              IconButton(
                                  icon: Icon(Icons.edit,
                                      color: AppColors.accent, size: 20),
                                  onPressed: () => _addOrEdit(b)),
                              IconButton(
                                  icon: Icon(Icons.delete,
                                      color: AppColors.danger, size: 20),
                                  onPressed: () async {
                                    await DatabaseHelper()
                                        .deleteBudget(b['id'] as int);
                                    _load();
                                  }),
                            ],
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: ratio,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(4),
                            backgroundColor: AppColors.border,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isOver
                                  ? AppColors.danger
                                  : (isNear
                                      ? AppColors.warning
                                      : AppColors.accent),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('Spent: RM ${spent.toStringAsFixed(2)}',
                                  style: TextStyle(
                                      fontSize: 12, color: AppColors.textMuted)),
                              Text('Limit: RM ${limit.toStringAsFixed(2)}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.text)),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addOrEdit(),
        backgroundColor: AppColors.accent,
        child: Icon(Icons.add, color: AppColors.onAccent),
      ),
    );
  }
}