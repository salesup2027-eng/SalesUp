import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/clock.dart';
import 'package:salesup/core/periods.dart';

void main() {
  // 2026-12-15 is a Tuesday; its Saturday week is 12-12 .. 12-18.
  final tue = parseIsoDate('2026-12-15');

  group('periodRange', () {
    test('today is a single day', () {
      expect(periodRange(Period.today, tue).toString(),
          '2026-12-15..2026-12-15');
    });
    test('week starts on Saturday by default', () {
      expect(periodRange(Period.week, tue).toString(),
          '2026-12-12..2026-12-18');
    });
    test('month spans the calendar month', () {
      expect(periodRange(Period.month, tue).toString(),
          '2026-12-01..2026-12-31');
      expect(periodRange(Period.month, parseIsoDate('2027-02-10')).toString(),
          '2027-02-01..2027-02-28');
    });
    test('custom week start', () {
      expect(
          periodRange(Period.week, tue, weekStartDay: DateTime.sunday)
              .toString(),
          '2026-12-13..2026-12-19');
    });
  });

  group('follow-up buckets', () {
    test('bounds', () {
      expect(bucketBounds(FollowUpBucket.overdue, tue),
          (from: null, to: '2026-12-14'));
      expect(bucketBounds(FollowUpBucket.today, tue),
          (from: '2026-12-15', to: '2026-12-15'));
      expect(bucketBounds(FollowUpBucket.thisWeek, tue),
          (from: '2026-12-15', to: '2026-12-18'));
      expect(bucketBounds(FollowUpBucket.all, tue), (from: null, to: null));
    });

    test('bucketFor groups dates', () {
      expect(bucketFor(null, tue), isNull);
      expect(bucketFor('2026-12-01', tue), FollowUpBucket.overdue);
      expect(bucketFor('2026-12-14', tue), FollowUpBucket.overdue);
      expect(bucketFor('2026-12-15', tue), FollowUpBucket.today);
      expect(bucketFor('2026-12-18', tue), FollowUpBucket.thisWeek);
      expect(bucketFor('2026-12-19', tue), isNull); // next week
    });

    test('a Friday "today" still ends the week on Friday', () {
      final fri = parseIsoDate('2026-12-18');
      expect(bucketBounds(FollowUpBucket.thisWeek, fri),
          (from: '2026-12-18', to: '2026-12-18'));
    });
  });
}
