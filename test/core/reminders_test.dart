import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/reminders.dart';

void main() {
  group('repeat', () {
    test('weekly adds 7 days, across the year end', () {
      expect(nextOccurrence('2026-12-29', RepeatRule.weekly), '2027-01-05');
    });
    test('monthly keeps the day or uses the last day of a short month', () {
      expect(nextOccurrence('2026-01-15', RepeatRule.monthly), '2026-02-15');
      expect(nextOccurrence('2026-01-31', RepeatRule.monthly), '2026-02-28');
      expect(nextOccurrence('2028-01-31', RepeatRule.monthly), '2028-02-29');
      expect(nextOccurrence('2026-12-10', RepeatRule.monthly), '2027-01-10');
    });
    test('none gives no next date', () {
      expect(nextOccurrence('2026-12-10', RepeatRule.none), isNull);
    });
  });

  group('alerts', () {
    final due = DateTime.utc(2026, 12, 20, 10, 0);
    test('one slot per offset, past ones dropped', () {
      final now = DateTime.utc(2026, 12, 19, 12, 0); // 22 h before
      final slots =
          plannedAlerts(due: due, offsets: [60, 1440, 0], now: now);
      // 1440 (1 day before = 19 Dec 10:00) has passed.
      expect(slots, [
        (1, DateTime.utc(2026, 12, 20, 9, 0)),
        (2, DateTime.utc(2026, 12, 20, 10, 0)),
      ]);
    });
    test('snooze uses slot 9', () {
      final now = DateTime.utc(2026, 12, 20, 11, 0); // after due
      final snooze = DateTime.utc(2026, 12, 20, 12, 0);
      expect(
          plannedAlerts(
              due: due, offsets: [60], now: now, snoozedUntil: snooze),
          [(9, snooze)]);
    });
    test('parse and format alert lists', () {
      expect(parseAlerts('60, 1440,x,60,-5'), [1440, 60]);
      expect(parseAlerts(null), isEmpty);
      expect(formatAlerts([60, 1440, 60]), '1440,60');
    });
    test('notification ids map back to the reminder', () {
      expect(notificationId(12, 3), 123);
      expect(notificationId(12, 99), 129);
      expect(seqFromNotificationId(129), 12);
    });
  });

  group('days and buckets', () {
    test('Friday is flagged as a day off; Saturday is a work day', () {
      expect(dayWarning('2026-12-18'), DayWarning.weekend); // Friday
      expect(dayWarning('2026-12-19'), DayWarning.none); // Saturday
      expect(dayWarning('2026-12-19', holidays: {'2026-12-19'}),
          DayWarning.holiday);
    });
    test('overdue / today / upcoming / done', () {
      final now = DateTime.utc(2026, 12, 15, 10, 0);
      ReminderBucket b(String d, String t, [String s = 'open']) =>
          bucketFor(dueDate: d, dueTime: t, status: s, now: now);
      expect(b('2026-12-15', '09:59'), ReminderBucket.overdue);
      expect(b('2026-12-15', '10:00'), ReminderBucket.overdue);
      expect(b('2026-12-14', '23:00'), ReminderBucket.overdue);
      expect(b('2026-12-15', '10:01'), ReminderBucket.today);
      expect(b('2026-12-16', '08:00'), ReminderBucket.upcoming);
      expect(b('2026-12-14', '08:00', 'done'), ReminderBucket.done);
    });
  });

  test('payment totals per currency', () {
    expect(
        totalsByCurrency([
          (1000.0, 'SDG'),
          (500.5, null),
          (20.0, 'USD'),
          (null, 'USD'),
        ]),
        {'SDG': 1500.5, 'USD': 20.0});
  });

  test('amounts: commas, Arabic digits, invalid', () {
    expect(parseAmount('1,250,000'), 1250000);
    expect(parseAmount('١٬٢٥٠٫٥'), 1250.5);
    expect(parseAmount(' '), isNull);
    expect(parseAmount('abc')!.isNaN, isTrue);
    expect(parseAmount('-5')!.isNaN, isTrue);
  });

  test('wall clock helpers', () {
    expect(wallClockIso(wallClock('2026-12-15', '07:05')), '2026-12-15T07:05');
    expect(parseWallClockIso('2026-12-15T07:05'),
        DateTime.utc(2026, 12, 15, 7, 5));
    expect(parseWallClockIso(''), isNull);
    expect(parseHhmm('25:00'), (9, 0));
  });
}
