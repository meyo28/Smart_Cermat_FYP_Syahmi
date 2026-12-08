import '../models/loan.dart';

/// What the AI Coach can still say when Gemini can't answer: a short summary
/// worked out on the phone from the user's own data. Needs no internet and
/// sends nothing anywhere.
class OfflineCoach {
  static const _malayWords = {
    'saya', 'aku', 'berapa', 'bila', 'bulan', 'belanja', 'perbelanjaan',
    'boleh', 'tak', 'tidak', 'duit', 'wang', 'bayar', 'bayaran', 'hutang',
    'pinjaman', 'simpan', 'simpanan', 'banyak', 'mampu', 'gaji', 'ini',
    'apa', 'kenapa', 'macam', 'mana', 'untuk', 'dengan', 'sudah', 'dah',
  };

  /// True if [text] looks like Bahasa Malaysia, so the summary can match it.
  static bool looksMalay(String text) {
    final words = text.toLowerCase().split(RegExp(r'[^a-z]+'));
    return words.where(_malayWords.contains).length >= 2 ||
        words.contains('berapa') ||
        words.contains('bila');
  }

  /// A summary of this month's spending, budgets and loans, or null if there
  /// is nothing to summarise yet.
  ///
  /// [transactions]: the transactions in view (any dates; expenses are
  /// negative). [budgets]: this month's budgets in view, rows with `category`
  /// and `monthlyLimit`. [loans]: all loans and BNPL plans.
  static String? summary({
    required List<Map<String, dynamic>> transactions,
    required List<Map<String, dynamic>> budgets,
    required List<Loan> loans,
    required double monthlyIncome,
    required DateTime now,
    bool malay = false,
  }) {
    final t = malay ? _bm : _en;
    final overview = LoanOverview.of(loans, now);
    if (transactions.isEmpty && budgets.isEmpty && overview.active.isEmpty) {
      return null;
    }

    final thisMonth = DateTime(now.year, now.month);
    final lastMonth = DateTime(now.year, now.month - 1);
    var spent = 0.0, received = 0.0, spentLastMonth = 0.0;
    final byCategory = <String, double>{};
    for (final tx in transactions) {
      final date = DateTime.tryParse(tx['date']?.toString() ?? '');
      final amount = (tx['amount'] as num?)?.toDouble() ?? 0;
      if (date == null) continue;
      final month = DateTime(date.year, date.month);
      if (month == thisMonth) {
        if (amount < 0) {
          spent += -amount;
          final cat = (tx['category'] as String?) ?? t.other;
          byCategory[cat] = (byCategory[cat] ?? 0) + -amount;
        } else {
          received += amount;
        }
      } else if (month == lastMonth && amount < 0) {
        spentLastMonth += -amount;
      }
    }

    final lines = <String>[t.intro, ''];
    final monthName = t.months[now.month - 1];

    // Spending this month.
    if (spent == 0 && received == 0) {
      lines.add(t.nothingThisMonth(monthName));
    } else {
      lines.add(t.thisMonth(monthName, _rm(spent), _rm(received)));
      if (spentLastMonth > 0) lines.add(t.lastMonth(_rm(spentLastMonth)));
    }

    // Biggest categories.
    if (byCategory.isNotEmpty) {
      final top = byCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final parts = [
        for (final e in top.take(3))
          '${e.key} ${_rm(e.value)} (${(e.value / spent * 100).round()}%)',
      ];
      lines.add(t.biggest(parts.join(', ')));
    }

    // Budgets: several wallets may each have one for the same category.
    final limits = <String, double>{};
    for (final b in budgets) {
      final cat = b['category'] as String?;
      final limit = (b['monthlyLimit'] as num?)?.toDouble() ?? 0;
      if (cat != null && limit > 0) limits[cat] = (limits[cat] ?? 0) + limit;
    }
    final over = <String>[], near = <String>[];
    for (final e in limits.entries) {
      final used = byCategory[e.key] ?? 0;
      if (used > e.value) {
        over.add('${e.key} (${_rm(used)} / ${_rm(e.value)})');
      } else if (used >= e.value * 0.8) {
        near.add('${e.key} (${(used / e.value * 100).round()}%)');
      }
    }
    if (over.isNotEmpty) lines.add(t.overBudget(over.join(', ')));
    if (near.isNotEmpty) lines.add(t.nearBudget(near.join(', ')));
    if (limits.isNotEmpty && over.isEmpty && near.isEmpty) {
      lines.add(t.budgetsOk);
    }

    // Loans and BNPL.
    if (overview.active.isNotEmpty) {
      final ratio = overview.commitmentRatio(monthlyIncome);
      lines.add(t.loans(overview.active.length, _rm(overview.monthlyCommitment),
          ratio == null ? null : (ratio * 100).round()));
      if (overview.overdueCount > 0) lines.add(t.overdue(overview.overdueCount));

      final upcoming = overview.active
          .where((l) => (l.daysUntilDue(now) ?? -1) >= 0)
          .toList()
        ..sort((a, b) => a.daysUntilDue(now)!.compareTo(b.daysUntilDue(now)!));
      if (upcoming.isNotEmpty) {
        final l = upcoming.first;
        final due = l.nextDueDate!;
        lines.add(t.nextPayment('${l.provider}: ${l.name}',
            _rm(l.installmentAmount), '${due.day} ${t.months[due.month - 1]}'));
      }
    }

    lines
      ..add('')
      ..add(t.outro);
    return lines
        .map((l) => l.isEmpty || l == t.intro || l == t.outro ? l : '• $l')
        .join('\n');
  }

  static String _rm(double v) => 'RM ${v.toStringAsFixed(2)}';

  static final _en = _Words(
    intro: "Here's a quick summary from your own data, worked out on your phone:",
    outro: 'For a full answer to your question, please try again a little later.',
    other: 'Other',
    months: const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug',
      'Sep', 'Oct', 'Nov', 'Dec'],
    nothingThisMonth: (m) => 'No spending recorded in $m yet.',
    thisMonth: (m, s, r) => '$m so far: spent $s, received $r.',
    lastMonth: (s) => 'Last month you spent $s in total.',
    biggest: (list) => 'Biggest spending: $list.',
    overBudget: (list) => 'Over budget: $list.',
    nearBudget: (list) => 'Close to the limit: $list.',
    budgetsOk: 'All your budgets are on track.',
    loans: (n, m, pct) => '$n active loan/BNPL plan${n == 1 ? '' : 's'}, '
        '$m a month${pct == null ? '' : ' ($pct% of your income)'}.',
    overdue: (n) => n == 1
        ? '1 payment is overdue. Pay it first to avoid late fees.'
        : '$n payments are overdue. Pay them first to avoid late fees.',
    nextPayment: (plan, amt, date) => 'Next payment: $plan, $amt on $date.',
  );

  static final _bm = _Words(
    intro: 'Ini ringkasan pantas daripada data anda sendiri, dikira di telefon anda:',
    outro: 'Untuk jawapan penuh kepada soalan anda, sila cuba lagi sebentar lagi.',
    other: 'Lain-lain',
    months: const ['Jan', 'Feb', 'Mac', 'Apr', 'Mei', 'Jun', 'Jul', 'Ogos',
      'Sep', 'Okt', 'Nov', 'Dis'],
    nothingThisMonth: (m) => 'Belum ada perbelanjaan direkodkan pada $m.',
    thisMonth: (m, s, r) => '$m setakat ini: belanja $s, terima $r.',
    lastMonth: (s) => 'Bulan lepas anda belanja $s secara keseluruhan.',
    biggest: (list) => 'Perbelanjaan terbesar: $list.',
    overBudget: (list) => 'Melebihi bajet: $list.',
    nearBudget: (list) => 'Hampir mencecah had: $list.',
    budgetsOk: 'Semua bajet anda masih terkawal.',
    loans: (n, m, pct) => '$n pelan pinjaman/BNPL aktif, $m sebulan'
        '${pct == null ? '' : ' ($pct% daripada pendapatan anda)'}.',
    overdue: (n) => '$n bayaran sudah lewat. Bayar dahulu untuk elak caj lewat.',
    nextPayment: (plan, amt, date) => 'Bayaran seterusnya: $plan, $amt pada $date.',
  );
}

class _Words {
  final String intro, outro, other, budgetsOk;
  final List<String> months;
  final String Function(String month) nothingThisMonth;
  final String Function(String month, String spent, String received) thisMonth;
  final String Function(String spent) lastMonth;
  final String Function(String list) biggest, overBudget, nearBudget;
  final String Function(int count, String monthly, int? percent) loans;
  final String Function(int count) overdue;
  final String Function(String plan, String amount, String date) nextPayment;

  const _Words({
    required this.intro,
    required this.outro,
    required this.other,
    required this.months,
    required this.nothingThisMonth,
    required this.thisMonth,
    required this.lastMonth,
    required this.biggest,
    required this.overBudget,
    required this.nearBudget,
    required this.budgetsOk,
    required this.loans,
    required this.overdue,
    required this.nextPayment,
  });
}
