import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/loan.dart';

Loan _loan({
  String provider = 'Atome',
  double amount = 100,
  int total = 3,
  int paid = 0,
  DateTime? due,
  int dueDay = 15,
}) =>
    Loan(
      name: 'Test',
      provider: provider,
      installmentAmount: amount,
      totalInstallments: total,
      paidInstallments: paid,
      nextDueDate: due ?? DateTime(2026, 12, 15),
      dueDay: dueDay,
    );

void main() {
  group('dates', () {
    test('next monthly due keeps the day', () {
      expect(Loan.nextMonthlyDue(DateTime(2026, 12, 15), 15),
          DateTime(2027, 1, 15));
    });

    test('31st falls back to the last day of short months', () {
      expect(Loan.nextMonthlyDue(DateTime(2027, 1, 31), 31),
          DateTime(2027, 2, 28));
      expect(Loan.nextMonthlyDue(DateTime(2027, 2, 28), 31),
          DateTime(2027, 3, 31));
      expect(Loan.nextMonthlyDue(DateTime(2028, 1, 31), 31),
          DateTime(2028, 2, 29)); // leap year
    });

    test('firstDue: later this month, or next month if the day has passed', () {
      expect(Loan.firstDue(DateTime(2026, 12, 1), 15), DateTime(2026, 12, 15));
      expect(Loan.firstDue(DateTime(2026, 12, 15), 15), DateTime(2026, 12, 15));
      expect(Loan.firstDue(DateTime(2026, 12, 20), 15), DateTime(2027, 1, 15));
      expect(Loan.firstDue(DateTime(2026, 12, 20), 31), DateTime(2026, 12, 31));
    });
  });

  group('status', () {
    final now = DateTime(2026, 12, 10, 14, 30);

    test('overdue, due soon, upcoming', () {
      expect(_loan(due: DateTime(2026, 12, 9)).status(now), LoanStatus.overdue);
      expect(_loan(due: DateTime(2026, 12, 10)).status(now), LoanStatus.dueSoon);
      expect(_loan(due: DateTime(2026, 12, 13)).status(now), LoanStatus.dueSoon);
      expect(_loan(due: DateTime(2026, 12, 14)).status(now), LoanStatus.upcoming);
    });

    test('time of day does not matter', () {
      expect(_loan(due: DateTime(2026, 12, 10)).daysUntilDue(now), 0);
    });

    test('completed wins', () {
      expect(_loan(paid: 3, due: DateTime(2020, 1, 1)).status(now),
          LoanStatus.completed);
    });
  });

  group('paying', () {
    test('a payment advances the due date and count', () {
      final next = _loan().afterPayment();
      expect(next.paidInstallments, 1);
      expect(next.nextDueDate, DateTime(2027, 1, 15));
      expect(next.remainingInstallments, 2);
      expect(next.remainingAmount, 200);
    });

    test('the last payment completes the plan', () {
      final done = _loan(paid: 2).afterPayment();
      expect(done.isCompleted, true);
      expect(done.nextDueDate, isNull);
      expect(done.remainingAmount, 0);
      expect(done.progress, 1);
    });
  });

  test('map round trip', () {
    final l = Loan(
      id: 4,
      name: 'Phone',
      provider: 'SPayLater',
      installmentAmount: 83.33,
      totalInstallments: 6,
      paidInstallments: 2,
      nextDueDate: DateTime(2026, 12, 5),
      dueDay: 5,
      reminderDays: 2,
      walletId: 3,
      note: 'n',
    );
    final back = Loan.fromMap(l.toMap());
    expect(back.id, 4);
    expect(back.provider, 'SPayLater');
    expect(back.installmentAmount, 83.33);
    expect(back.nextDueDate, DateTime(2026, 12, 5));
    expect(back.walletId, 3);
    expect(back.reminderDays, 2);
  });

  group('loansForAi', () {
    final now = DateTime(2026, 12, 10);

    test('empty when there are no plans', () {
      expect(loansForAi([], 2000, now), '');
    });

    test('lists plans with due info and totals', () {
      final text = loansForAi([
        _loan(amount: 83.33, paid: 1, due: DateTime(2026, 12, 15)),
        _loan(
            provider: 'Bank financing',
            amount: 400,
            total: 12,
            due: DateTime(2026, 12, 8)),
      ], 2000, now);
      expect(text, contains('Atome: Test, RM 83.33 per month, 1 of 3 paid'));
      expect(text, contains('RM 166.66 left'));
      expect(text, contains('next due 15 Dec 2026 (in 5 days)'));
      expect(text, contains('OVERDUE by 2 days'));
      expect(text, contains('Total due every month: RM 483.33'));
      expect(text, contains('24% of it')); // 483.33 / 2000
      expect(text, contains('overdue: 1'));
    });

    test('says so when income is unknown', () {
      expect(loansForAi([_loan()], 0, now), contains('income is not known'));
    });

    test('all paid is a one-liner', () {
      final text = loansForAi([_loan(paid: 3)], 2000, now);
      expect(text, contains('all fully paid'));
      expect(text, isNot(contains('per month')));
    });

    test('long lists are capped', () {
      final loans = List.generate(20, (_) => _loan(amount: 10));
      final text = loansForAi(loans, 5000, now);
      expect(text, contains('and 5 more plans'));
      expect(RegExp('per month').allMatches(text).length, 15);
    });
  });

  group('overview', () {
    final now = DateTime(2026, 12, 10);

    test('totals ignore finished plans', () {
      final o = LoanOverview.of([
        _loan(amount: 100, total: 3, paid: 1),
        _loan(amount: 50, total: 2, paid: 2),
      ], now);
      expect(o.active.length, 1);
      expect(o.monthlyCommitment, 100);
      expect(o.totalRemaining, 200);
    });

    test('healthy ratio gives no warning', () {
      final o = LoanOverview.of([_loan(amount: 100)], now);
      expect(o.commitmentRatio(2000), closeTo(0.05, 1e-9));
      expect(o.warnings(2000), isEmpty);
    });

    test('watch between 20% and 35%, high above', () {
      final watch = LoanOverview.of([_loan(amount: 500)], now).warnings(2000);
      expect(watch.single.level, WarningLevel.watch);
      expect(watch.single.message, contains('25%'));

      final high = LoanOverview.of([_loan(amount: 900)], now).warnings(2000);
      expect(high.single.level, WarningLevel.high);
    });

    test('overdue is listed first', () {
      final o = LoanOverview.of([
        _loan(amount: 900, due: DateTime(2026, 12, 1)),
      ], now);
      final w = o.warnings(2000);
      expect(w.first.message, contains('overdue'));
      expect(w.length, 2);
    });

    test('asks for income when it is unknown', () {
      final w = LoanOverview.of([_loan()], now).warnings(0);
      expect(w.single.level, WarningLevel.info);
    });

    test('three BNPL plans at once is flagged', () {
      final o = LoanOverview.of([
        _loan(amount: 10),
        _loan(amount: 10, provider: 'SPayLater'),
        _loan(amount: 10, provider: 'Grab PayLater'),
      ], now);
      expect(o.activeBnplCount, 3);
      expect(o.warnings(5000).any((w) => w.message.contains('3 BNPL')), true);
    });

    test('bank financing is not counted as BNPL', () {
      final o = LoanOverview.of([
        _loan(provider: 'Bank financing'),
        _loan(provider: 'Other'),
      ], now);
      expect(o.activeBnplCount, 0);
    });

    test('no plans, no warnings', () {
      expect(LoanOverview.of([], now).warnings(1000), isEmpty);
    });
  });
}
