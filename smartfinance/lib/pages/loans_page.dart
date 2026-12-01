import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/database_helper.dart';
import '../models/loan.dart';
import '../models/wallet_state.dart';
import '../services/loan_reminders.dart';
import 'loan_calculator_page.dart';
import 'loan_editor_sheet.dart';

const _brand = Color(0xFF00796B);
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _rm(double v) => 'RM ${v.toStringAsFixed(2)}';
String _date(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

class LoansPage extends StatefulWidget {
  const LoansPage({super.key});

  @override
  State<LoansPage> createState() => _LoansPageState();
}

class _LoansPageState extends State<LoansPage> {
  List<Loan> _loans = [];
  double _income = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = DatabaseHelper();
    final loans = await db.getLoans();

    // Monthly income: the figure from Profile, else what came in this month.
    var income =
        ((await db.getProfile())?['monthlyIncome'] as num?)?.toDouble() ?? 0;
    if (income <= 0) {
      final month = await db.getTransactionsForMonth(DateTime.now());
      income = month.fold<double>(0, (s, t) {
        final a = (t['amount'] as num).toDouble();
        return a > 0 ? s + a : s;
      });
    }

    if (!mounted) return;
    setState(() {
      _loans = loans;
      _income = income;
      _loading = false;
    });
  }

  Future<void> _edit([Loan? loan]) async {
    final saved = await showLoanEditor(context, existing: loan);
    if (saved == true) _load();
  }

  Future<void> _delete(Loan loan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this plan?'),
        content: Text(
            '"${loan.name}" will be removed. Payments you already recorded as expenses stay in your transactions.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true || loan.id == null) return;
    await DatabaseHelper().deleteLoan(loan.id!);
    await LoanReminders.sync();
    _load();
  }

  Future<void> _pay(Loan loan) async {
    final ws = context.read<WalletState>();
    final wallets = ws.wallets;
    var record = true;
    int? walletId = wallets.any((w) => w['id'] == loan.walletId)
        ? loan.walletId
        : ws.activeWalletId;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Pay instalment ${loan.paidInstallments + 1} of '
              '${loan.totalInstallments}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${loan.provider}: ${loan.name}'),
              const SizedBox(height: 4),
              Text(_rm(loan.installmentAmount),
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                activeThumbColor: _brand,
                title: const Text('Also record as an expense'),
                subtitle: const Text('Counts toward your budget and reports'),
                value: record,
                onChanged: (v) => setD(() => record = v),
              ),
              if (record && wallets.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: walletId,
                  isDense: true,
                  decoration: const InputDecoration(
                      labelText: 'From wallet', border: OutlineInputBorder()),
                  items: [
                    for (final w in wallets)
                      DropdownMenuItem(
                        value: w['id'] as int,
                        child: Text((w['name'] ?? '').toString()),
                      ),
                  ],
                  onChanged: (v) => setD(() => walletId = v),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: _brand),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Mark as paid'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || loan.id == null) return;

    final updated = await DatabaseHelper().payLoanInstallment(
      loan.id!,
      recordExpense: record,
      walletId: walletId,
    );
    await LoanReminders.sync();
    await _load();
    if (!mounted) return;
    if (updated != null && updated.isCompleted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('"${loan.name}" is fully paid. Well done!')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final overview = LoanOverview.of(_loans, now);
    final active = _loans.where((l) => !l.isCompleted).toList();
    final finished = _loans.where((l) => l.isCompleted).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loans & BNPL'),
        actions: [
          IconButton(
            tooltip: 'Loan calculator',
            icon: const Icon(Icons.calculate_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoanCalculatorPage()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        backgroundColor: const Color(0xFF161618),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add plan'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  if (_loans.isEmpty)
                    _emptyState()
                  else ...[
                    _overviewCard(overview),
                    const SizedBox(height: 16),
                    for (final l in active) _loanCard(l, now),
                    if (finished.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                        child: Text('Finished',
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Colors.grey.shade700)),
                      ),
                      for (final l in finished) _loanCard(l, now),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 60, 24, 0),
      child: Column(
        children: [
          Icon(Icons.event_repeat, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 14),
          const Text('No plans yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
            'Track Atome, SPayLater, Grab PayLater and bank financing here. '
            'We will remind you before each payment is due.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _brand),
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            label: const Text('Add your first plan'),
          ),
        ],
      ),
    );
  }

  Widget _overviewCard(LoanOverview o) {
    final ratio = o.commitmentRatio(_income);
    final warnings = o.warnings(_income);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF161618),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Due every month',
              style: TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 4),
          Text(_rm(o.monthlyCommitment),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
            o.active.isEmpty
                ? 'Nothing left to pay'
                : '${o.active.length} active plan${o.active.length == 1 ? '' : 's'}'
                    ' · ${_rm(o.totalRemaining)} left to pay',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          if (ratio != null && o.active.isNotEmpty) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Colors.white24,
                color: ratio > 0.35
                    ? Colors.redAccent
                    : ratio >= 0.20
                        ? Colors.amber
                        : Colors.greenAccent,
              ),
            ),
            const SizedBox(height: 6),
            Text('${(ratio * 100).round()}% of your monthly income',
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
          if (warnings.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final w in warnings) _warningRow(w),
          ],
        ],
      ),
    );
  }

  Widget _warningRow(LoanWarning w) {
    final (icon, color) = switch (w.level) {
      WarningLevel.high => (Icons.error_outline, Colors.redAccent),
      WarningLevel.watch => (Icons.warning_amber_rounded, Colors.amber),
      WarningLevel.info => (Icons.info_outline, Colors.lightBlueAccent),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(w.message,
                style: const TextStyle(color: Colors.white, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  Widget _loanCard(Loan l, DateTime now) {
    final status = l.status(now);
    final (dueText, dueColor) = _dueLabel(l, status, now);
    final done = status == LoanStatus.completed;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: done ? Colors.grey.shade100 : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: status == LoanStatus.overdue
                ? Colors.red.shade200
                : Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(l.provider,
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _brand)),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: Colors.grey.shade600),
                onSelected: (v) => v == 'edit' ? _edit(l) : _delete(l),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(dueText,
                          style: TextStyle(
                              fontSize: 12.5,
                              color: dueColor,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_rm(l.installmentAmount),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    Text('per month',
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade600)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: l.progress.clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: Colors.grey.shade200,
                color: done ? Colors.grey : _brand,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    done
                        ? '${l.totalInstallments} of ${l.totalInstallments} paid'
                        : '${l.paidInstallments} of ${l.totalInstallments} paid'
                            ' · ${_rm(l.remainingAmount)} left',
                    style:
                        TextStyle(fontSize: 12, color: Colors.grey.shade700),
                  ),
                ),
                if (!done)
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: _brand,
                    ),
                    onPressed: () => _pay(l),
                    child: const Text('Mark paid'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  (String, Color) _dueLabel(Loan l, LoanStatus s, DateTime now) {
    final days = l.daysUntilDue(now);
    switch (s) {
      case LoanStatus.completed:
        return ('Fully paid', Colors.grey.shade600);
      case LoanStatus.overdue:
        final n = -(days ?? 0);
        return ('Overdue by $n day${n == 1 ? '' : 's'}', Colors.red.shade700);
      case LoanStatus.dueSoon:
        final text = days == 0
            ? 'Due today'
            : days == 1
                ? 'Due tomorrow'
                : 'Due in $days days';
        return (text, Colors.orange.shade800);
      case LoanStatus.upcoming:
        return ('Next payment ${_date(l.nextDueDate!)}', Colors.grey.shade700);
    }
  }
}
