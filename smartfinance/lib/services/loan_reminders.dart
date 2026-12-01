import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/database_helper.dart';
import '../models/loan.dart';

/// One notification to show at a wall-clock time.
class ReminderPlan {
  final int id;
  final DateTime at;
  final String title;
  final String body;
  const ReminderPlan(this.id, this.at, this.title, this.body);
}

/// Due-date reminders for the Loans & BNPL tracker. Fires at 9 AM, the chosen
/// number of days before each payment, and again on the day itself.
class LoanReminders {
  static const _hour = 9;
  static const _channelId = 'loan_due';

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  /// What to show and when. Pure (no plugin calls), so it can be tested.
  /// Times already in the past are dropped. [now] is wall-clock time.
  static List<ReminderPlan> plan(List<Loan> loans, DateTime now) {
    final out = <ReminderPlan>[];
    for (final l in loans) {
      final id = l.id;
      final due = l.nextDueDate;
      if (id == null || due == null || l.isCompleted) continue;

      final day = DateTime(due.year, due.month, due.day);
      final amount = 'RM ${l.installmentAmount.toStringAsFixed(2)}';
      final what = '${l.provider}: ${l.name}';
      final dueText = '${day.day} ${_months[day.month - 1]}';

      final onDay = DateTime(day.year, day.month, day.day, _hour);
      if (l.reminderDays > 0) {
        final early = DateTime(day.year, day.month, day.day - l.reminderDays, _hour);
        if (early.isAfter(now)) {
          final when = l.reminderDays == 1
              ? 'tomorrow'
              : 'in ${l.reminderDays} days';
          out.add(ReminderPlan(id * 10, early, 'Payment due $when',
              '$what: $amount is due $dueText.'));
        }
      }
      if (onDay.isAfter(now)) {
        out.add(ReminderPlan(id * 10 + 1, onDay, 'Payment due today',
            '$what: pay $amount today.'));
      }
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Malaysia time (UTC+8, no daylight saving). The bundled time zone data
  /// only lists the main zone names, and "Asia/Kuala_Lumpur" is just an alias
  /// of "Asia/Singapore" there, so fall back to it (identical clock).
  /// Needs `initializeTimeZones()` to have run.
  @visibleForTesting
  static tz.Location malaysiaLocation() {
    for (final name in const ['Asia/Kuala_Lumpur', 'Asia/Singapore']) {
      try {
        return tz.getLocation(name);
      } catch (_) {
        // Not in this copy of the data; try the next name.
      }
    }
    throw StateError('No UTC+8 time zone available for loan reminders');
  }

  static Future<void> _init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(malaysiaLocation());
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _ready = true;
  }

  /// Re-schedules reminders to match the saved plans. Never throws: a
  /// reminder problem must not break saving a plan.
  static Future<void> sync() async {
    if (!_supported) return;
    try {
      await _init();
      final loans = await DatabaseHelper().getLoans();
      await _plugin.cancelAllPendingNotifications();

      final clock = tz.TZDateTime.now(tz.local);
      final now = DateTime(
          clock.year, clock.month, clock.day, clock.hour, clock.minute);
      final plans = plan(loans, now);
      if (plans.isEmpty) return;

      // Android 13+ asks the user the first time there is something to remind.
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();

      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Loan & BNPL due dates',
          channelDescription: 'Reminders before a loan or BNPL payment is due',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );

      for (final p in plans) {
        await _plugin.zonedSchedule(
          id: p.id,
          title: p.title,
          body: p.body,
          scheduledDate: tz.TZDateTime(
              tz.local, p.at.year, p.at.month, p.at.day, p.at.hour, p.at.minute),
          notificationDetails: details,
          // Inexact needs no special permission; a few minutes' drift is fine.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('Loan reminders could not be scheduled: $e');
    }
  }

  /// Removes every scheduled reminder (used on logout, so the next person on
  /// this phone does not get this account's reminders).
  static Future<void> cancelAll() async {
    if (!_supported) return;
    try {
      await _init();
      await _plugin.cancelAllPendingNotifications();
    } catch (e) {
      debugPrint('Loan reminders could not be cleared: $e');
    }
  }
}
