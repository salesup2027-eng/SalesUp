import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/clock.dart';
import 'package:salesup/core/dates.dart';

DateTime d(String s) => parseIsoDate(s);

void main() {
  group('weekStartFor (Saturday start)', () {
    test('every day of a week maps to its Saturday', () {
      // 2026-12-12 is a Saturday.
      for (var i = 0; i < 7; i++) {
        final day = d('2026-12-12').add(Duration(days: i));
        expect(isoDate(weekStartFor(day)), '2026-12-12', reason: isoDate(day));
      }
      expect(isoDate(weekStartFor(d('2026-12-11'))), '2026-12-05'); // Friday
    });

    test('matches Excel TODAY()-MOD(WEEKDAY(TODAY())-7,7)', () {
      // Excel WEEKDAY: Sun=1..Sat=7. Simulate for a range of dates.
      for (var day = d('2026-01-01');
          day.isBefore(d('2027-01-01'));
          day = day.add(const Duration(days: 1))) {
        final excelWeekday = day.weekday % 7 + 1;
        final excelStart = day.subtract(Duration(days: (excelWeekday - 7) % 7));
        expect(weekStartFor(day), excelStart, reason: isoDate(day));
      }
    });

    test('week spanning month and year end', () {
      final r = weekRange(d('2026-12-31'));
      expect(r.toString(), '2026-12-26..2027-01-01');
    });

    test('other start day', () {
      expect(isoDate(weekStartFor(d('2026-12-16'), weekStartDay: DateTime.sunday)),
          '2026-12-13');
    });
  });

  group('month', () {
    test('monthRange', () {
      expect(monthRange(d('2026-02-14')).toString(), '2026-02-01..2026-02-28');
      expect(monthRange(d('2028-02-14')).toString(), '2028-02-01..2028-02-29');
    });

    test('calendar blocks 1–7 … 29–EOM', () {
      expect(monthCalendarBlocks(d('2026-12-05')).map((e) => '$e').toList(), [
        '2026-12-01..2026-12-07',
        '2026-12-08..2026-12-14',
        '2026-12-15..2026-12-21',
        '2026-12-22..2026-12-28',
        '2026-12-29..2026-12-31',
      ]);
      expect(monthCalendarBlocks(d('2026-02-01')).length, 4);
    });

    test('Saturday-week blocks clipped to the month', () {
      // Dec 2026: 1st is Tuesday.
      expect(monthWeekBlocks(d('2026-12-05')).map((e) => '$e').toList(), [
        '2026-12-01..2026-12-04',
        '2026-12-05..2026-12-11',
        '2026-12-12..2026-12-18',
        '2026-12-19..2026-12-25',
        '2026-12-26..2026-12-31',
      ]);
    });
  });

  group('working days', () {
    test('Sat–Thu default excludes Fridays', () {
      // Dec 2026 has 31 days and 4 Fridays (4, 11, 18, 25).
      expect(workingDaysIn(monthRange(d('2026-12-01'))), 27);
    });

    test('Excel NETWORKDAYS.INTL weekend 7 (Fri+Sat) gives Sun–Thu', () {
      final sunThu = {7, 1, 2, 3, 4};
      // Dec 2026 has 4 Saturdays (5, 12, 19, 26) as well.
      expect(workingDaysIn(monthRange(d('2026-12-01')), workingDays: sunThu), 23);
    });

    test('holidays are excluded', () {
      expect(
        workingDaysIn(monthRange(d('2026-12-01')), holidays: {'2026-12-19', '2026-12-25'}),
        26, // the 25th is a Friday anyway
      );
    });

    test('parse/format weekday set', () {
      expect(parseWeekdaySet('6,7,1,2,3,4'), defaultWorkingDays);
      expect(parseWeekdaySet('x, 9, 5'), {5});
      expect(formatWeekdaySet({6, 7}), '6,7');
    });
  });
}
