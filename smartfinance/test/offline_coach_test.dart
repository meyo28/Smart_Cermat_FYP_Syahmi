import 'package:flutter_test/flutter_test.dart';
import 'package:smartfinance/models/loan.dart';
import 'package:smartfinance/services/offline_coach.dart';

final _now = DateTime(2026, 12, 10, 14);

Map<String, dynamic> _tx(double amount, String category, DateTime date) =>
    {'amount': amount, 'category': category, 'date': date.toIso8601String()};

Loan _loan(String name, double amount, DateTime due, {int paid = 0}) => Loan(
      name: name,
      provider: 'Atome',
      installmentAmount: amount,
      totalInstallments: 3,
      paidInstallments: paid,
      nextDueDate: due,
      dueDay: due.day,
    );

String? _summary({
  List<Map<String, dynamic>> txs = const [],
  List<Map<String, dynamic>> budgets = const [],
  List<Loan> loans = const [],
  double income = 0,
  bool malay = false,
}) =>
    OfflineCoach.summary(
      transactions: txs,
      budgets: budgets,
      loans: loans,
      monthlyIncome: income,
      now: _now,
      malay: malay,
    );

void main() {
  group('summary', () {
    test('is null when there is nothing to summarise', () {
      expect(_summary(), isNull);
      // A finished plan alone is nothing to talk about either.
      expect(_summary(loans: [_loan('Old', 50, DateTime(2026, 9, 1), paid: 3)]),
          isNull);
    });

    test('adds up this month, ranks categories and mentions last month', () {
      final s = _summary(txs: [
        _tx(-30, 'Food', DateTime(2026, 12, 2)),
        _tx(-20, 'Food', DateTime(2026, 12, 5)),
        _tx(-40, 'Transport', DateTime(2026, 12, 6)),
        _tx(-10, 'Shopping', DateTime(2026, 12, 7)),
        _tx(1500, 'Salary', DateTime(2026, 12, 1)),
        _tx(-200, 'Food', DateTime(2026, 11, 20)), // last month
        _tx(-999, 'Food', DateTime(2026, 9, 20)), // older: ignored
      ])!;
      expect(s, contains('Dec so far: spent RM 100.00, received RM 1500.00.'));
      expect(s, contains('Last month you spent RM 200.00 in total.'));
      expect(
          s,
          contains('Biggest spending: Food RM 50.00 (50%), '
              'Transport RM 40.00 (40%), Shopping RM 10.00 (10%).'));
    });

    test('says so when nothing was spent this month', () {
      final s = _summary(txs: [_tx(-50, 'Food', DateTime(2026, 11, 3))])!;
      expect(s, contains('No spending recorded in Dec yet.'));
      expect(s, isNot(contains('Biggest spending')));
    });

    test('flags budgets that are over or close to the limit', () {
      final s = _summary(
        txs: [
          _tx(-120, 'Food', DateTime(2026, 12, 3)),
          _tx(-85, 'Transport', DateTime(2026, 12, 3)),
          _tx(-10, 'Bills', DateTime(2026, 12, 3)),
        ],
        budgets: [
          {'category': 'Food', 'monthlyLimit': 100},
          {'category': 'Transport', 'monthlyLimit': 100},
          {'category': 'Bills', 'monthlyLimit': 100},
        ],
      )!;
      expect(s, contains('Over budget: Food (RM 120.00 / RM 100.00).'));
      expect(s, contains('Close to the limit: Transport (85%).'));
      expect(s, isNot(contains('Bills (')));
    });

    test('adds up budgets for the same category in different wallets', () {
      final s = _summary(
        txs: [_tx(-150, 'Food', DateTime(2026, 12, 3))],
        budgets: [
          {'category': 'Food', 'monthlyLimit': 100},
          {'category': 'Food', 'monthlyLimit': 100},
        ],
      )!;
      expect(s, contains('All your budgets are on track.'));
    });

    test('covers loans: total, share of income, overdue and next payment', () {
      final s = _summary(
        loans: [
          _loan('Phone', 100, DateTime(2026, 12, 20)),
          _loan('Shoes', 50, DateTime(2026, 12, 12)),
          _loan('Bag', 50, DateTime(2026, 12, 1)), // overdue
        ],
        income: 2000,
      )!;
      expect(s,
          contains('3 active loan/BNPL plans, RM 200.00 a month (10% of your income).'));
      expect(s, contains('1 payment is overdue.'));
      expect(s, contains('Next payment: Atome: Shoes, RM 50.00 on 12 Dec.'));
    });

    test('leaves out the income share when income is unknown', () {
      final s = _summary(loans: [_loan('Phone', 100, DateTime(2026, 12, 20))])!;
      expect(s, contains('1 active loan/BNPL plan, RM 100.00 a month.'));
    });

    test('can answer in Bahasa Malaysia', () {
      final s = _summary(
        txs: [_tx(-30, 'Food', DateTime(2026, 12, 2))],
        loans: [_loan('Phone', 100, DateTime(2026, 12, 20))],
        malay: true,
      )!;
      expect(s, startsWith('Ini ringkasan pantas'));
      expect(s, contains('Dis setakat ini: belanja RM 30.00, terima RM 0.00.'));
      expect(s, contains('Bayaran seterusnya: Atome: Phone, RM 100.00 pada 20 Dis.'));
    });
  });

  group('looksMalay', () {
    test('spots Malay questions', () {
      expect(OfflineCoach.looksMalay('Berapa saya belanja bulan ini?'), isTrue);
      expect(OfflineCoach.looksMalay('Bila bayaran PayLater saya?'), isTrue);
      expect(OfflineCoach.looksMalay('boleh ke saya mampu beli phone'), isTrue);
    });

    test('leaves English questions alone', () {
      expect(OfflineCoach.looksMalay('How much on food?'), isFalse);
      expect(OfflineCoach.looksMalay('Analyze my spending'), isFalse);
      expect(OfflineCoach.looksMalay('Can I afford a new BNPL plan?'), isFalse);
    });
  });
}
