import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/category_data.dart';
import '../models/database_helper.dart';
import '../theme/app_theme.dart';

class TransactionForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  final bool initialIsIncome;
  final int? defaultWalletId; // NEW: pre-select this wallet
  final void Function(Map<String, dynamic> tx) onSave;
  final VoidCallback onCancel;

  const TransactionForm({
    super.key,
    this.initial,
    this.initialIsIncome = false,
    this.defaultWalletId,
    required this.onSave,
    required this.onCancel,
  });

  @override
  State<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<TransactionForm> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _amountController;
  late TextEditingController _customCategoryController;
  late TextEditingController _noteController;

  late bool _isIncome;
  String _category = 'Food';

  /// Key from [paymentMethods], or null when not chosen (it is optional).
  String? _method;

  List<Map<String, dynamic>> _wallets = [];
  int? _walletId;
  bool _walletsLoading = true;

  @override
  void initState() {
    super.initState();
    _isIncome = widget.initialIsIncome;
    _titleController = TextEditingController(text: widget.initial?['title'] ?? '');
    final initAmt = widget.initial?['amount'];
    _amountController = TextEditingController(
        text: initAmt != null ? initAmt.abs().toStringAsFixed(2) : '');
    _customCategoryController = TextEditingController();
    _noteController = TextEditingController(text: widget.initial?['note'] ?? '');
    final initCat = widget.initial?['category']?.toString();
    if (initCat != null) {
      final list = _isIncome ? incomeCategories : expenseCategories;
      if (list.any((c) => c.name == initCat)) {
        _category = initCat;
      } else {
        _category = 'Other';
        _customCategoryController.text = initCat;
      }
    } else {
      _category = _isIncome ? 'Salary' : 'Food';
    }
    _walletId = (widget.initial?['wallet_id'] as int?) ?? widget.defaultWalletId;
    _method = getPaymentMethod(widget.initial?['paymentMethod']?.toString())?.key;
    _loadWallets();
  }

  Future<void> _loadWallets() async {
    final list = await DatabaseHelper().getWallets();
    if (!mounted) return;
    setState(() {
      _wallets = list;
      if (_walletId == null && list.isNotEmpty) {
        _walletId = list.first['id'] as int;
      }
      _walletsLoading = false;
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _customCategoryController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _switchMode(bool income) {
    if (_isIncome == income) return;
    setState(() {
      _isIncome = income;
      _category = income ? 'Salary' : 'Food';
      _customCategoryController.clear();
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_walletId == null) return;
    final raw = double.parse(_amountController.text.replaceAll(',', '.'));
    final signed = _isIncome ? raw.abs() : -raw.abs();
    final cat = _category == 'Other'
        ? (_customCategoryController.text.trim().isEmpty
            ? 'Other'
            : _customCategoryController.text.trim())
        : _category;

    widget.onSave({
      'title': _titleController.text.trim(),
      'category': cat,
      'amount': signed,
      'date': widget.initial?['date'] ?? DateTime.now().toIso8601String(),
      'isScanned': widget.initial?['isScanned'] ?? 0,
      'note': _noteController.text.trim(),
      'account': widget.initial?['account'] ?? 'Default',
      'wallet_id': _walletId,
      // null clears it when editing, so un-choosing a method sticks.
      'paymentMethod': _method,
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = _isIncome ? incomeCategories : expenseCategories;
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _modeButton('Expense', Icons.remove_circle_outline, !_isIncome,
                  AppColors.danger, () => _switchMode(false)),
              const SizedBox(width: 10),
              _modeButton('Income', Icons.add_circle_outline, _isIncome,
                  AppColors.success, () => _switchMode(true)),
            ],
          ),
          const SizedBox(height: 16),

          // ---- Wallet dropdown ----
          if (_walletsLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else
            DropdownButtonFormField<int>(
              initialValue: _walletId,
              decoration: const InputDecoration(
                labelText: 'Wallet',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.account_balance_wallet),
              ),
              items: _wallets
                  .map((w) => DropdownMenuItem<int>(
                        value: w['id'] as int,
                        child: Text(w['name'] as String),
                      ))
                  .toList(),
              onChanged: (v) => setState(() => _walletId = v),
              validator: (v) => v == null ? 'Choose a wallet' : null,
            ),
          const SizedBox(height: 16),

          // ---- Payment method (optional) ----
          Text(_isIncome ? 'Received by (optional)' : 'Paid with (optional)',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in paymentMethods)
                ChoiceChip(
                  avatar: Icon(m.icon,
                      size: 18,
                      color: _method == m.key
                          ? AppColors.onAccent
                          : AppColors.textMuted),
                  label: Text(m.label),
                  selected: _method == m.key,
                  showCheckmark: false,
                  selectedColor: AppColors.accent,
                  labelStyle: TextStyle(
                      color: _method == m.key ? AppColors.onAccent : AppColors.text),
                  // Tapping the chosen one again clears it.
                  onSelected: (_) => setState(
                      () => _method = _method == m.key ? null : m.key),
                ),
            ],
          ),
          const SizedBox(height: 16),

          TextFormField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
            ],
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            decoration: const InputDecoration(
              prefixText: 'RM ',
              labelText: 'Amount',
              border: OutlineInputBorder(),
              prefixStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Enter an amount';
              final d = double.tryParse(v);
              if (d == null || d <= 0) return 'Amount must be > 0';
              return null;
            },
          ),
          const SizedBox(height: 16),

          TextFormField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Title (e.g., GrabFood, Salary)',
              border: OutlineInputBorder(),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
          ),
          const SizedBox(height: 16),

          Text(_isIncome ? 'Income Category' : 'Expense Category',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: categories.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              childAspectRatio: 0.85,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, i) {
              final c = categories[i];
              final selected = c.name == _category;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _category = c.name),
                child: Container(
                  decoration: BoxDecoration(
                    color: selected ? c.color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
                    border: Border.all(
                      color: selected ? c.color : AppColors.border,
                      width: selected ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(c.icon, color: selected ? c.color : AppColors.textMuted),
                      const SizedBox(height: 4),
                      Text(c.name,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight:
                                  selected ? FontWeight.bold : FontWeight.normal,
                              color:
                                  // Pale category colours are hard to read as text
                                  // on the Light look, so use the normal text colour there.
                                  selected
                                      ? (AppColors.isDark ? c.color : AppColors.text)
                                      : AppColors.textMuted)),
                    ],
                  ),
                ),
              );
            },
          ),

          if (_category == 'Other') ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _customCategoryController,
              decoration: const InputDecoration(
                labelText: 'Custom category (e.g., Yuran, Takaful)',
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Please name your category'
                  : null,
            ),
          ],
          const SizedBox(height: 12),

          TextFormField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    _isIncome ? AppColors.success : AppColors.accent,
              ),
              onPressed: _submit,
              child: Text('Save Transaction',
                  style: TextStyle(color: AppColors.onAccent, fontSize: 16)),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _modeButton(String label, IconData icon, bool selected, Color color,
      VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color : AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  color: selected ? AppColors.onAccent : AppColors.textMuted,
                  size: 18),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      color: selected ? AppColors.onAccent : AppColors.textMuted,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}