import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:smartfinance/models/loan.dart';
import 'package:smartfinance/services/loan_reminders.dart';

Loan _loan({
  int? id = 7,
  int reminderDays = 1,
  DateTime? due,
  int paid = 0,
  int total = 3,
}) =>
    Loan(
      id: id,
      name: 'Phone case',
      provider: 'Atome',
      installmentAmount: 83.3,
      totalInstallments: total,
      paidInstallments: paid,
      nextDueDate: due ?? DateTime(2026, 12, 15),
      dueDay: 15,
      reminderDays: reminderDays,
    );

void main() {
  test('Malaysia time zone is found and is UTC+8', () {
    // This failed on a real phone: "Asia/Kuala_Lumpur" is not in the data.
    tzdata.initializeTimeZones();
    final loc = LoanReminders.malaysiaLocation();
    final nineAm = tz.TZDateTime(loc, 2026, 12, 15, 9);
    expect(nineAm.timeZoneOffset, const Duration(hours: 8));
    expect(nineAm.toUtc(), DateTime.utc(2026, 12, 15, 1));
  });

  final now = DateTime(2026, 12, 10, 12, 0);

  test('early reminder and due-day reminder, both at 9 AM', () {
    final p = LoanReminders.plan([_loan()], now);
    expect(p.length, 2);
    expect(p[0].at, DateTime(2026, 12, 14, 9));
    expect(p[0].title, 'Payment due tomorrow');
    expect(p[0].body, contains('RM 83.30'));
    expect(p[0].body, contains('15 Dec'));
    expect(p[1].at, DateTime(2026, 12, 15, 9));
    expect(p[1].title, 'Payment due today');
  });

  test('multi-day wording and unique ids', () {
    final p = LoanReminders.plan([_loan(reminderDays: 3)], now);
    expect(p[0].title, 'Payment due in 3 days');
    expect(p.map((e) => e.id).toSet().length, 2);
    expect(p[0].id, 70);
    expect(p[1].id, 71);
  });

  test('reminder on the day only when reminderDays is 0', () {
    final p = LoanReminders.plan([_loan(reminderDays: 0)], now);
    expect(p.length, 1);
    expect(p.single.title, 'Payment due today');
  });

  test('past times are skipped', () {
    // The early reminder (9 AM on the 14th) is already over; only the due day is left.
    final p = LoanReminders.plan([_loan()], DateTime(2026, 12, 14, 10));
    expect(p.length, 1);
    expect(p.single.at, DateTime(2026, 12, 15, 9));

    // Due today but after 9 AM: nothing left to send.
    expect(
        LoanReminders.plan([_loan(due: DateTime(2026, 12, 10))], now), isEmpty);
  });

  test('overdue, finished and unsaved plans get nothing', () {
    expect(
        LoanReminders.plan([_loan(due: DateTime(2026, 12, 1))], now), isEmpty);
    expect(LoanReminders.plan([_loan(paid: 3)], now), isEmpty);
    expect(LoanReminders.plan([_loan(id: null)], now), isEmpty);
  });

  test('sorted by time across plans', () {
    final p = LoanReminders.plan([
      _loan(id: 1, due: DateTime(2026, 12, 20)),
      _loan(id: 2, due: DateTime(2026, 12, 12)),
    ], now);
    expect(p.first.id, 20);
    expect(p.last.at, DateTime(2026, 12, 20, 9));
  });
}
