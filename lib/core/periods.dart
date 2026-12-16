import 'clock.dart';
import 'dates.dart';

/// Summary period on Home (Today / This week / This month).
enum Period { today, week, month }

/// Date range of [period] around [today] (UTC midnight dates).
DateRange periodRange(
  Period period,
  DateTime today, {
  int weekStartDay = DateTime.saturday,
  int weekLength = 7,
}) {
  final d = dateOnly(today);
  return switch (period) {
    Period.today => DateRange(d, d),
    Period.week => weekRange(d, weekStartDay: weekStartDay, length: weekLength),
    Period.month => monthRange(d),
  };
}

/// Follow-up queues (Follow-ups tab and Home strip), from the next follow-up
/// date of each open (not Closed) interaction. [all] is the whole log.
enum FollowUpBucket { overdue, today, thisWeek, all }

/// Inclusive `YYYY-MM-DD` bounds of [bucket]; a null bound is open.
/// Overdue = before today; Today = today; This week = today to the end of
/// the current week; All = no bounds.
({String? from, String? to}) bucketBounds(
  FollowUpBucket bucket,
  DateTime today, {
  int weekStartDay = DateTime.saturday,
  int weekLength = 7,
}) {
  final d = dateOnly(today);
  final weekEnd =
      weekRange(d, weekStartDay: weekStartDay, length: weekLength).to;
  return switch (bucket) {
    FollowUpBucket.overdue => (
        from: null,
        to: isoDate(d.subtract(const Duration(days: 1)))
      ),
    FollowUpBucket.today => (from: isoDate(d), to: isoDate(d)),
    FollowUpBucket.thisWeek => (from: isoDate(d), to: isoDate(weekEnd)),
    FollowUpBucket.all => (from: null, to: null),
  };
}

/// Which bucket a next follow-up date falls in, or null (none / later).
FollowUpBucket? bucketFor(
  String? nextFollowUp,
  DateTime today, {
  int weekStartDay = DateTime.saturday,
  int weekLength = 7,
}) {
  if (nextFollowUp == null) return null;
  final todayIso = isoDate(dateOnly(today));
  final c = nextFollowUp.compareTo(todayIso);
  if (c < 0) return FollowUpBucket.overdue;
  if (c == 0) return FollowUpBucket.today;
  final weekEnd = isoDate(
      weekRange(today, weekStartDay: weekStartDay, length: weekLength).to);
  return nextFollowUp.compareTo(weekEnd) <= 0 ? FollowUpBucket.thisWeek : null;
}
