import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/category_data.dart';
import '../models/database_helper.dart';
import '../models/wallet_state.dart';
import '../widgets/wallet_card.dart';
import '../theme/app_theme.dart';

/// Remembers, per logged-in user, whether the first-wallet setup was done.
class WalletSetup {
  // Same session key that AuthService stores the logged-in user under.
  static const _sessionKey = 'finai_logged_in_user';

  static Future<String> _flagKey() async {
    final prefs = await SharedPreferences.getInstance();
    final user = prefs.get(_sessionKey)?.toString() ?? 'default';
    return 'wallet_setup_done_$user';
  }

  static Future<bool> isDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(await _flagKey()) ?? false;
  }

  static Future<void> markDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(await _flagKey(), true);
  }
}

/// Full-screen wallet form.
/// - isSetup: shown right after sign up/login ("Set up your first wallet").
///   Calls [onDone] when finished or skipped.
/// - otherwise: add/edit from My Wallets; pops with `true` when saved.
class WalletEditorPage extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final bool isSetup;
  final VoidCallback? onDone;

  const WalletEditorPage({
    super.key,
    this.existing,
    this.isSetup = false,
    this.onDone,
  });

  @override
  State<WalletEditorPage> createState() => _WalletEditorPageState();
}

class _WalletEditorPageState extends State<WalletEditorPage> {
  static const List<(String, String)> _tabs = [
    ('bank', 'Bank'),
    ('ewallet', 'E-Wallet'),
    ('cash', 'Cash'),
    ('credit', 'Credit'),
    ('other', 'Other'),
  ];

  late String _type;
  String? _bank;
  String _design = 'obsidian';
  String? _imagePath;
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _balCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = (e?['type'] as String?) ?? 'bank';
    _bank = e?['bank'] as String?;
    _design = (e?['design'] as String?) ?? 'obsidian';
    _imagePath = e?['imagePath'] as String?;
    _nameCtrl.text = (e?['name'] as String?) ?? '';
    if (e != null) {
      _balCtrl.text =
          ((e['startingBalance'] as num?) ?? 0).toDouble().toStringAsFixed(2);
    }
    _nameCtrl.addListener(() => setState(() {}));
    _balCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balCtrl.dispose();
    super.dispose();
  }

  String get _typeLabel => walletTypes
      .firstWhere((t) => t.key == _type, orElse: () => walletTypes.last)
      .label;

  double get _balance =>
      double.tryParse(_balCtrl.text.replaceAll(',', '').trim()) ?? 0;

  List<BankInfo> get _bankOptions {
    if (_type == 'ewallet') {
      return bankList.where((b) => b.type == 'ewallet').toList();
    }
    if (_type == 'bank' || _type == 'credit') {
      return bankList.where((b) => b.type == 'bank').toList();
    }
    return const [];
  }

  void _selectType(String t) {
    setState(() {
      _type = t;
      final ok = _bankOptions.any((b) => b.key == _bank);
      if (!ok) _bank = null;
    });
  }

  void _selectBank(BankInfo b) {
    final prev = bankByKey(_bank);
    setState(() {
      final current = _nameCtrl.text.trim();
      if (current.isEmpty || current == prev?.name) {
        _nameCtrl.text = b.name;
      }
      _bank = (_bank == b.key) ? null : b.key;
    });
  }

  Future<void> _pickImage() async {
    try {
      final path = await pickCardImage();
      if (path != null && mounted) {
        setState(() {
          _imagePath = path;
          _design = 'custom';
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open the gallery: $e')),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);

    final db = DatabaseHelper();
    final ws = context.read<WalletState>();
    final bank = bankByKey(_bank);
    var name = _nameCtrl.text.trim();
    if (name.isEmpty) name = bank?.name ?? _typeLabel;

    final design = designByKey(_design);
    final chip = _design == 'custom'
        ? (bank?.color ?? AppColors.accent)
        : design.swatch;

    final data = <String, dynamic>{
      'name': name,
      'type': _type,
      'icon': _type,
      'bank': _bank,
      'design': _design,
      'imagePath': _design == 'custom' ? _imagePath : null,
      'color': chip.toARGB32(),
      'startingBalance': _balance,
    };

    try {
      int? selectId;
      final existing = widget.existing;
      if (existing != null) {
        await db.updateWallet(existing['id'] as int, data);
      } else if (widget.isSetup) {
        // A fresh install already has a placeholder "Cash" wallet. If it is
        // the only wallet and has no transactions, turn it into the new one.
        final wallets = await db.getWallets();
        final hasTx = await db.hasAnyTransactions();
        if (wallets.length == 1 && !hasTx) {
          final id = wallets.first['id'] as int;
          await db.updateWallet(id, data);
          selectId = id;
        } else {
          selectId = await db.insertWallet(data);
        }
      } else {
        await db.insertWallet(data);
      }

      await ws.refreshAfterWalletChange();
      if (selectId != null) ws.select(selectId);

      if (widget.isSetup) {
        await WalletSetup.markDone();
        if (!mounted) return;
        widget.onDone?.call();
      } else {
        if (!mounted) return;
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save the wallet: $e')),
      );
    }
  }

  Future<void> _skip() async {
    await WalletSetup.markDone();
    if (!mounted) return;
    widget.onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isSetup = widget.isSetup;
    final isEdit = widget.existing != null;
    final previewName = _nameCtrl.text.trim().isEmpty
        ? (isSetup ? 'Main account' : _typeLabel)
        : _nameCtrl.text.trim();

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: isSetup
          ? null
          : AppBar(
              title: Text(isEdit ? 'Edit wallet' : 'New wallet',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              backgroundColor: Colors.transparent,
              elevation: 0,
            ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            if (isSetup) ...[
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _saving ? null : _skip,
                  child: const Text('Skip for now'),
                ),
              ),
              const Text('Set up your first wallet',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                'Your main account for everyday spending. You can edit it or add more later.',
                style: TextStyle(color: AppColors.textMuted, height: 1.4),
              ),
              const SizedBox(height: 20),
            ],

            // Live preview
            WalletCardView(
              title: previewName,
              subtitle: _typeLabel,
              bigText: 'RM ${_balance.toStringAsFixed(2)}',
              bankKey: _bank,
              icon: walletIcon(_type),
              designKey: _design,
              imagePath: _imagePath,
            ),
            const SizedBox(height: 20),

            // Type, bank, name
            _panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _typeTabs(),
                  if (_bankOptions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      _type == 'ewallet'
                          ? 'E-wallet (optional)'
                          : 'Bank (optional)',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 8),
                    _bankPicker(),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: _fieldDecoration('Name', hint: previewName),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Balance
            _panel(
              child: TextField(
                controller: _balCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: _fieldDecoration(
                  isEdit ? 'Starting balance' : 'Balance today',
                  hint: '0.00',
                  prefix: 'RM ',
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Design
            _panel(
              child: CardDesignPicker(
                designKey: _design,
                imagePath: _imagePath,
                onSelectDesign: (k) => setState(() => _design = k),
                onPickImage: _pickImage,
              ),
            ),
            const SizedBox(height: 24),

            SizedBox(
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: AppColors.onAccent),
                      )
                    : Text(
                        isSetup ? 'Start using SmartCermat' : 'Save wallet',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- UI helpers ---------------------------------------------------------
  Widget _panel({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  InputDecoration _fieldDecoration(String label,
      {String? hint, String? prefix}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefix,
      filled: true,
      fillColor: AppColors.surfaceHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _typeTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final t in _tabs)
            Expanded(
              child: GestureDetector(
                onTap: () => _selectType(t.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: _type == t.$1 ? AppColors.surfaceTop : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: _type == t.$1
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    t.$2,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          _type == t.$1 ? FontWeight.w700 : FontWeight.w500,
                      color: _type == t.$1 ? Colors.black : AppColors.textMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bankPicker() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final b in _bankOptions)
            GestureDetector(
              onTap: () => _selectBank(b),
              child: Container(
                width: 76,
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _bank == b.key
                        ? AppColors.accent
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Column(
                  children: [
                    BankBadge(bank: b, size: 36),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        b.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}