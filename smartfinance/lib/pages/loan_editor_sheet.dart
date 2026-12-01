import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/loan.dart';
import '../models/wallet_state.dart';
import '../services/loan_reminders.dart';
import '../theme/app_theme.dart';

Color get _brand => AppColors.accent;

/// Opens the add/edit sheet. Returns true if something was saved.
Future<bool?> showLoanEditor(BuildContext context, {Loan? existing}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => LoanEditorSheet(existing: existing),
  );
}

class LoanEditorSheet extends StatefulWidget {
  final Loan? existing;
  const LoanEditorSheet({super.key, this.existing});

  @override
  State<LoanEditorSheet> createState() => _LoanEditorSheetState();
}

class _LoanEditorSheetState extends State<LoanEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _total;
  late final TextEditingController _paid;
  late final TextEditingController _note;

  late String _provider;
  late int _dueDay;
  late int _reminderDays;
  int? _walletId;
  bool _saving = false;

  static const _reminderOptions = {
    0: 'On the due date',
    1: '1 day before',
    3: '3 days before',
    7: '1 week before',
  };

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _provider = e?.provider ?? loanProviders.first.name;
    _name = TextEditingController(text: e?.name ?? '');
    _amount = TextEditingController(
        text: e == null ? '' : e.installmentAmount.toStringAsFixed(2));
    _total = TextEditingController(
        text: '${e?.totalInstallments ?? loanProviders.first.defaultInstallments}');
    _paid = TextEditingController(text: '${e?.paidInstallments ?? 0}');
    _note = TextEditingController(text: e?.note ?? '');
    _dueDay = e?.dueDay ?? DateTime.now().day.clamp(1, 31);
    _reminderDays = _reminderOptions.containsKey(e?.reminderDays)
        ? e!.reminderDays
        : 1;
    _walletId = e?.walletId;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _total.dispose();
    _paid.dispose();
    _note.dispose();
    super.dispose();
  }

  void _pickProvider(LoanProvider p) {
    setState(() {
      _provider = p.name;
      // New plans get the usual instalment count for that provider.
      if (!_editing) _total.text = '${p.defaultInstallments}';
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final amount = double.parse(_amount.text.trim().replaceAll(',', '.'));
    final total = int.parse(_total.text.trim());
    final paid = int.parse(_paid.text.trim()).clamp(0, total);
    final done = paid >= total;
    final old = widget.existing;

    // Keep the existing due date unless the due day changed.
    DateTime? due;
    if (done) {
      due = null;
    } else if (old != null && old.nextDueDate != null && old.dueDay == _dueDay) {
      due = old.nextDueDate;
    } else {
      due = Loan.firstDue(DateTime.now(), _dueDay);
    }

    final loan = Loan(
      id: old?.id,
      name: _name.text.trim(),
      provider: _provider,
      installmentAmount: amount,
      totalInstallments: total,
      paidInstallments: paid,
      nextDueDate: due,
      dueDay: _dueDay,
      reminderDays: _reminderDays,
      walletId: _walletId,
      note: _note.text.trim(),
    );

    final db = DatabaseHelper();
    if (_editing) {
      await db.updateLoan(loan);
    } else {
      await db.insertLoan(loan);
    }
    await LoanReminders.sync();
    if (mounted) Navigator.pop(context, true);
  }

  InputDecoration _dec(String label, {String? hint, String? prefix}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefix,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    final wallets = context.read<WalletState>().wallets;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_editing ? 'Edit plan' : 'New plan',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final p in loanProviders)
                    ChoiceChip(
                      label: Text(p.name),
                      selected: _provider == p.name,
                      selectedColor: _brand.withValues(alpha: 0.15),
                      onSelected: (_) => _pickProvider(p),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: _dec('What is it for?', hint: 'e.g. Phone case'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Give it a name' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _amount,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: _dec('Each payment', prefix: 'RM '),
                      validator: (v) {
                        final n = double.tryParse(
                            (v ?? '').trim().replaceAll(',', '.'));
                        return (n == null || n <= 0) ? 'Enter an amount' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _total,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _dec('No. of payments'),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        return (n == null || n < 1 || n > 360)
                            ? '1 to 360'
                            : null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _paid,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: _dec('Already paid'),
                      validator: (v) {
                        final n = int.tryParse((v ?? '').trim());
                        final total = int.tryParse(_total.text.trim()) ?? 0;
                        if (n == null) return 'Enter 0 if none';
                        return n > total ? 'More than total' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _dueDay,
                      isDense: true,
                      decoration: _dec('Due day of month'),
                      items: [
                        for (var d = 1; d <= 31; d++)
                          DropdownMenuItem(value: d, child: Text('$d')),
                      ],
                      onChanged: (v) => setState(() => _dueDay = v ?? _dueDay),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _reminderDays,
                isDense: true,
                decoration: _dec('Remind me'),
                items: [
                  for (final e in _reminderOptions.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) =>
                    setState(() => _reminderDays = v ?? _reminderDays),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: wallets.any((w) => w['id'] == _walletId)
                    ? _walletId
                    : null,
                isDense: true,
                decoration: _dec('Pay from wallet'),
                items: [
                  const DropdownMenuItem<int?>(
                      value: null, child: Text('Ask me each time')),
                  for (final w in wallets)
                    DropdownMenuItem<int?>(
                      value: w['id'] as int,
                      child: Text((w['name'] ?? '').toString()),
                    ),
                ],
                onChanged: (v) => setState(() => _walletId = v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                decoration: _dec('Note (optional)'),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _brand),
                      onPressed: _saving ? null : _save,
                      child: Text(_editing ? 'Save' : 'Add plan'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
