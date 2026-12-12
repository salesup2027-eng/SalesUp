import 'clock.dart';

/// Dart weekday numbers: Monday = 1 … Saturday = 6, Sunday = 7.
/// Default working days: Saturday–Thursday (Friday off).
const Set<int> defaultWorkingDays = {
  DateTime.saturday,
  DateTime.sunday,
  DateTime.monday,
  DateTime.tuesday,
  DateTime.wednesday,
  DateTime.thursday,
};

/// A closed date range [from]..[to] (both inclusive, UTC midnight).
class DateRange {
  const DateRange(this.from, this.to);
  final DateTime from;
  final DateTime to;

  String get fromIso => isoDate(from);
  String get toIso => isoDate(to);

  int get dayCount => to.difference(from).inDays + 1;

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => '$fromIso..$toIso';
}

/// Start of the week containing [d]. Default start day is Saturday.
DateTime weekStartFor(DateTime d, {int weekStartDay = DateTime.saturday}) {
  final day = dateOnly(d);
  final diff = (day.weekday - weekStartDay) % 7;
  return day.subtract(Duration(days: diff));
}

/// The week containing [d]: start .. start + (length − 1).
DateRange weekRange(
  DateTime d, {
  int weekStartDay = DateTime.saturday,
  int length = 7,
}) {
  final start = weekStartFor(d, weekStartDay: weekStartDay);
  return DateRange(start, start.add(Duration(days: length - 1)));
}

/// 1st .. last day of the month containing [d].
DateRange monthRange(DateTime d) {
  final first = DateTime.utc(d.year, d.month, 1);
  final last = DateTime.utc(d.year, d.month + 1, 0);
  return DateRange(first, last);
}

/// Excel-style monthly breakdown: calendar blocks 1–7, 8–14, 15–21, 22–28,
/// 29–EOM (the last block is omitted in a 28-day February).
List<DateRange> monthCalendarBlocks(DateTime d) {
  final month = monthRange(d);
  final blocks = <DateRange>[];
  for (var start = month.from;
      !start.isAfter(month.to);
      start = start.add(const Duration(days: 7))) {
    final end = start.add(const Duration(days: 6));
    blocks.add(DateRange(start, end.isAfter(month.to) ? month.to : end));
  }
  return blocks;
}

/// Alternative monthly breakdown: weeks starting on [weekStartDay], clipped
/// to the month.
List<DateRange> monthWeekBlocks(
  DateTime d, {
  int weekStartDay = DateTime.saturday,
}) {
  final month = monthRange(d);
  final blocks = <DateRange>[];
  var start = month.from;
  while (!start.isAfter(month.to)) {
    final weekEnd = weekStartFor(start, weekStartDay: weekStartDay)
        .add(const Duration(days: 6));
    final end = weekEnd.isAfter(month.to) ? month.to : weekEnd;
    blocks.add(DateRange(start, end));
    start = end.add(const Duration(days: 1));
  }
  return blocks;
}

/// Number of working days in [range]: weekday is in [workingDays] and the
/// date (`YYYY-MM-DD`) is not in [holidays].
int workingDaysIn(
  DateRange range, {
  Set<int> workingDays = defaultWorkingDays,
  Set<String> holidays = const {},
}) {
  var count = 0;
  for (var day = range.from;
      !day.isAfter(range.to);
      day = day.add(const Duration(days: 1))) {
    if (workingDays.contains(day.weekday) && !holidays.contains(isoDate(day))) {
      count++;
    }
  }
  return count;
}

/// "6,7,1,2,3,4" ⇄ {6,7,1,2,3,4}
Set<int> parseWeekdaySet(String s) => s
    .split(',')
    .map((e) => int.tryParse(e.trim()))
    .whereType<int>()
    .where((d) => d >= 1 && d <= 7)
    .toSet();

String formatWeekdaySet(Set<int> days) => days.join(',');
