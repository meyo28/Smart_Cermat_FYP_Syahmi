// Loans & BNPL tracker: plain-Dart model and rules (no Flutter, no database),
// so it is easy to test.

/// Where a plan comes from. [bnpl] providers also feed the "too many BNPL
/// plans" warning.
class LoanProvider {
  final String name;
  final bool bnpl;
  final int defaultInstallments;
  const LoanProvider(this.name, this.bnpl, this.defaultInstallments);
}

/// The plan types the app ships with. The server can replace them (see [LoanRules]).
const List<LoanProvider> defaultLoanProviders = [
  LoanProvider('Atome', true, 3),
  LoanProvider('SPayLater', true, 3),
  LoanProvider('Grab PayLater', true, 3),
  LoanProvider('Bank financing', false, 12),
  LoanProvider('Other', false, 6),
];

/// The plan types currently on offer (the defaults, or what the server sent).
List<LoanProvider> get loanProviders => LoanRules.providers;

bool isBnplProvider(String provider) =>
    loanProviders.any((p) => p.name == provider && p.bnpl);

/// When the Loans tracker starts to warn: the share of monthly income that
/// instalments take ("watch" and "high"), and how many BNPL plans at once is
/// too many.
class LoanThresholds {
  final double watch;
  final double high;
  final int bnplCount;
  const LoanThresholds({this.watch = 0.20, this.high = 0.35, this.bnplCount = 3});

  static const defaults = LoanThresholds();

  /// Values that make no sense (from a damaged or hand-edited response) are
  /// rejected, so the app keeps its safe defaults.
  static LoanThresholds? tryParse(Object? json) {
    if (json is! Map) return null;
    final w = json['watch'], h = json['high'], c = json['bnpl_count'];
    if (w is! num || h is! num || c is! num) return null;
    if (c != c.toInt()) return null;
    final t = LoanThresholds(
        watch: w.toDouble(), high: h.toDouble(), bnplCount: c.toInt());
    final ok = t.watch > 0 &&
        t.watch < 1 &&
        t.high > 0 &&
        t.high <= 1 &&
        t.watch < t.high &&
        t.bnplCount >= 1 &&
        t.bnplCount <= 20;
    return ok ? t : null;
  }

  Map<String, dynamic> toJson() =>
      {'watch': watch, 'high': high, 'bnpl_count': bnplCount};
}

/// The loan settings in force right now. Starts as the built-in defaults and is
/// updated when the server sends its own (see Cloud).
class LoanRules {
  LoanRules._();

  static LoanThresholds thresholds = LoanThresholds.defaults;
  static List<LoanProvider> providers = defaultLoanProviders;

  /// Parses the server's plan types; null if the list is unusable.
  static List<LoanProvider>? tryParseProviders(Object? json) {
    if (json is! List || json.isEmpty || json.length > 12) return null;
    final out = <LoanProvider>[];
    final seen = <String>{};
    for (final item in json) {
      if (item is! Map) return null;
      final name = item['name'];
      final n = item['installments'];
      final bnpl = item['bnpl'];
      if (name is! String || name.trim().isEmpty || name.length > 30) return null;
      if (n is! num || n != n.toInt() || n < 1 || n > 360) return null;
      if (!seen.add(name.trim().toLowerCase())) return null;
      out.add(LoanProvider(name.trim(), bnpl == true, n.toInt()));
    }
    return out;
  }

  static void apply({LoanThresholds? thresholds, List<LoanProvider>? providers}) {
    if (thresholds != null) LoanRules.thresholds = thresholds;
    if (providers != null) LoanRules.providers = providers;
  }

  static void reset() {
    thresholds = LoanThresholds.defaults;
    providers = defaultLoanProviders;
  }
}

enum LoanStatus { overdue, dueSoon, upcoming, completed }

/// A payment plan paid back in equal monthly instalments.
class Loan {
  final int? id;
  final String name; // what it was for, e.g. "Phone case"
  final String provider; // one of [loanProviders], or custom text
  final double installmentAmount;
  final int totalInstallments;
  final int paidInstallments;

  /// The next instalment's due date (date only). null once fully paid.
  final DateTime? nextDueDate;

  /// Day of the month instalments fall on (1-31). Short months use their last day.
  final int dueDay;

  /// Reminder this many days before the due date (0 = on the day).
  final int reminderDays;

  /// Wallet used when a payment is recorded as an expense. null = active wallet.
  final int? walletId;
  final String note;

  const Loan({
    this.id,
    required this.name,
    required this.provider,
    required this.installmentAmount,
    required this.totalInstallments,
    this.paidInstallments = 0,
    required this.nextDueDate,
    required this.dueDay,
    this.reminderDays = 1,
    this.walletId,
    this.note = '',
  });

  bool get isBnpl => isBnplProvider(provider);
  bool get isCompleted => paidInstallments >= totalInstallments;
  int get remainingInstallments =>
      (totalInstallments - paidInstallments).clamp(0, totalInstallments);
  double get totalAmount => installmentAmount * totalInstallments;
  double get remainingAmount => installmentAmount * remainingInstallments;
  double get progress =>
      totalInstallments == 0 ? 1 : paidInstallments / totalInstallments;

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Whole days from [now] until the next due date (negative = overdue).
  int? daysUntilDue(DateTime now) {
    final due = nextDueDate;
    if (due == null) return null;
    return dateOnly(due).difference(dateOnly(now)).inDays;
  }

  LoanStatus status(DateTime now) {
    if (isCompleted) return LoanStatus.completed;
    final days = daysUntilDue(now);
    if (days == null) return LoanStatus.completed;
    if (days < 0) return LoanStatus.overdue;
    if (days <= 3) return LoanStatus.dueSoon;
    return LoanStatus.upcoming;
  }

  /// The same [dueDay] one month after [current]. 31 Jan -> 28/29 Feb -> 31 Mar.
  static DateTime nextMonthlyDue(DateTime current, int dueDay) {
    final y = current.year + (current.month == 12 ? 1 : 0);
    final m = current.month == 12 ? 1 : current.month + 1;
    final lastDay = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, dueDay > lastDay ? lastDay : dueDay);
  }

  /// First due date on or after [from] for an instalment day, used when a new
  /// plan is created.
  static DateTime firstDue(DateTime from, int dueDay) {
    final today = dateOnly(from);
    final lastThis = DateTime(today.year, today.month + 1, 0).day;
    final thisMonth = DateTime(today.year, today.month,
        dueDay > lastThis ? lastThis : dueDay);
    if (!thisMonth.isBefore(today)) return thisMonth;
    return nextMonthlyDue(thisMonth, dueDay);
  }

  Loan copyWith({
    String? name,
    String? provider,
    double? installmentAmount,
    int? totalInstallments,
    int? paidInstallments,
    DateTime? Function()? nextDueDate,
    int? dueDay,
    int? reminderDays,
    int? Function()? walletId,
    String? note,
  }) {
    return Loan(
      id: id,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      installmentAmount: installmentAmount ?? this.installmentAmount,
      totalInstallments: totalInstallments ?? this.totalInstallments,
      paidInstallments: paidInstallments ?? this.paidInstallments,
      nextDueDate: nextDueDate != null ? nextDueDate() : this.nextDueDate,
      dueDay: dueDay ?? this.dueDay,
      reminderDays: reminderDays ?? this.reminderDays,
      walletId: walletId != null ? walletId() : this.walletId,
      note: note ?? this.note,
    );
  }

  /// The plan after one more instalment is paid.
  Loan afterPayment() {
    final paid = paidInstallments + 1;
    final done = paid >= totalInstallments;
    return copyWith(
      paidInstallments: paid,
      nextDueDate: () => done || nextDueDate == null
          ? null
          : nextMonthlyDue(nextDueDate!, dueDay),
    );
  }

  Map<String, dynamic> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'provider': provider,
        'installmentAmount': installmentAmount,
        'totalInstallments': totalInstallments,
        'paidInstallments': paidInstallments,
        'nextDueDate': nextDueDate == null ? null : _fmt(nextDueDate!),
        'dueDay': dueDay,
        'reminderDays': reminderDays,
        'wallet_id': walletId,
        'note': note,
      };

  factory Loan.fromMap(Map<String, dynamic> m) {
    final due = m['nextDueDate'] as String?;
    return Loan(
      id: m['id'] as int?,
      name: (m['name'] as String?) ?? '',
      provider: (m['provider'] as String?) ?? 'Other',
      installmentAmount: (m['installmentAmount'] as num?)?.toDouble() ?? 0,
      totalInstallments: (m['totalInstallments'] as num?)?.toInt() ?? 0,
      paidInstallments: (m['paidInstallments'] as num?)?.toInt() ?? 0,
      nextDueDate: due == null ? null : DateTime.tryParse(due),
      dueDay: (m['dueDay'] as num?)?.toInt() ?? 1,
      reminderDays: (m['reminderDays'] as num?)?.toInt() ?? 1,
      walletId: (m['wallet_id'] as num?)?.toInt(),
      note: (m['note'] as String?) ?? '',
    );
  }

  static String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

const _monthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// A plain-text summary of the user's loans for the AI Coach. Empty when
/// there are no plans, so the coach prompt stays unchanged for those users.
String loansForAi(List<Loan> loans, double monthlyIncome, DateTime now) {
  if (loans.isEmpty) return '';
  final o = LoanOverview.of(loans, now);
  final b = StringBuffer();

  if (o.active.isEmpty) {
    return '${loans.length} loan/BNPL plan(s) recorded, all fully paid.';
  }

  const maxPlans = 15;
  for (final l in o.active.take(maxPlans)) {
    final days = l.daysUntilDue(now);
    final due = l.nextDueDate == null
        ? ''
        : ', next due ${l.nextDueDate!.day} ${_monthNames[l.nextDueDate!.month - 1]} '
            '${l.nextDueDate!.year}'
            '${days == null ? '' : days < 0 ? ' (OVERDUE by ${-days} day${days == -1 ? '' : 's'})' : days == 0 ? ' (today)' : ' (in $days day${days == 1 ? '' : 's'})'}';
    b.writeln('- ${l.provider}: ${l.name}, '
        'RM ${l.installmentAmount.toStringAsFixed(2)} per month, '
        '${l.paidInstallments} of ${l.totalInstallments} paid, '
        'RM ${l.remainingAmount.toStringAsFixed(2)} left$due');
  }
  if (o.active.length > maxPlans) {
    b.writeln('- ...and ${o.active.length - maxPlans} more plans');
  }

  b.writeln('Total due every month: RM ${o.monthlyCommitment.toStringAsFixed(2)}; '
      'total still to pay: RM ${o.totalRemaining.toStringAsFixed(2)}; '
      'BNPL plans running: ${o.activeBnplCount}; overdue: ${o.overdueCount}.');

  final ratio = o.commitmentRatio(monthlyIncome);
  if (ratio != null) {
    b.writeln('Monthly income: RM ${monthlyIncome.toStringAsFixed(2)}; '
        'instalments are ${(ratio * 100).round()}% of it.');
  } else {
    b.writeln('Monthly income is not known.');
  }
  return b.toString().trim();
}

enum WarningLevel { info, watch, high }

class LoanWarning {
  final WarningLevel level;
  final String message;
  const LoanWarning(this.level, this.message);
}

/// Totals and plain-language warnings across all plans.
class LoanOverview {
  final List<Loan> active;
  final double monthlyCommitment;
  final double totalRemaining;
  final int overdueCount;
  final int activeBnplCount;

  const LoanOverview._(this.active, this.monthlyCommitment, this.totalRemaining,
      this.overdueCount, this.activeBnplCount);

  factory LoanOverview.of(List<Loan> loans, DateTime now) {
    final active = loans.where((l) => !l.isCompleted).toList();
    return LoanOverview._(
      active,
      active.fold(0.0, (s, l) => s + l.installmentAmount),
      active.fold(0.0, (s, l) => s + l.remainingAmount),
      active.where((l) => l.status(now) == LoanStatus.overdue).length,
      active.where((l) => l.isBnpl).length,
    );
  }

  /// Share of [monthlyIncome] that goes to instalments, or null without income.
  double? commitmentRatio(double monthlyIncome) =>
      monthlyIncome > 0 ? monthlyCommitment / monthlyIncome : null;

  /// General guidance only, not financial advice. Most serious first.
  List<LoanWarning> warnings(double monthlyIncome, {LoanThresholds? thresholds}) {
    final t = thresholds ?? LoanRules.thresholds;
    final out = <LoanWarning>[];
    if (active.isEmpty) return out;

    if (overdueCount > 0) {
      out.add(LoanWarning(
        WarningLevel.high,
        overdueCount == 1
            ? '1 payment is overdue. Late fees add up, so pay it first.'
            : '$overdueCount payments are overdue. Late fees add up, so pay them first.',
      ));
    }

    final ratio = commitmentRatio(monthlyIncome);
    if (ratio == null) {
      out.add(const LoanWarning(
        WarningLevel.info,
        'Add your monthly income in Profile to see how big your instalments are compared to it.',
      ));
    } else {
      final pct = (ratio * 100).round();
      if (ratio > t.high) {
        out.add(LoanWarning(
          WarningLevel.high,
          'Instalments take $pct% of your monthly income. That is high; '
          'many advisers suggest staying under 30%.',
        ));
      } else if (ratio >= t.watch) {
        out.add(LoanWarning(
          WarningLevel.watch,
          'Instalments take $pct% of your monthly income. Be careful about '
          'adding new plans.',
        ));
      }
    }

    if (activeBnplCount >= t.bnplCount) {
      out.add(LoanWarning(
        WarningLevel.watch,
        'You have $activeBnplCount BNPL plans running at once. It is easy to '
        'lose track; try finishing one before starting another.',
      ));
    }
    return out;
  }
}
