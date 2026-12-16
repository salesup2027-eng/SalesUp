import 'clock.dart';
import 'dates.dart';

/// Reminder kinds. The code is what the database stores.
enum ReminderKind {
  meeting('MEETING'),
  payment('PAYMENT'),
  call('CALL');

  const ReminderKind(this.code);
  final String code;

  static ReminderKind fromCode(String? code) => ReminderKind.values
      .firstWhere((k) => k.code == code, orElse: () => ReminderKind.call);
}

enum RepeatRule {
  none('none'),
  weekly('weekly'),
  monthly('monthly');

  const RepeatRule(this.code);
  final String code;

  static RepeatRule fromCode(String? code) => RepeatRule.values
      .firstWhere((r) => r.code == code, orElse: () => RepeatRule.none);
}

abstract final class ReminderStatus {
  static const open = 'open';
  static const done = 'done';
}

/// Alert choices offered on the form (minutes before the due time).
const List<int> alertChoices = [0, 15, 60, 180, 1440, 2880];

/// Default alerts: 1 day and 1 hour before.
const List<int> defaultAlerts = [1440, 60];

/// Currencies offered for payment reminders and credit limits.
const List<String> currencies = ['SDG', 'USD', 'EUR', 'AED', 'SAR', 'EGP'];

/// `1440,60` ⇄ [1440, 60] (sorted largest first, duplicates removed).
List<int> parseAlerts(String? s) {
  final set = <int>{
    for (final p in (s ?? '').split(','))
      if (int.tryParse(p.trim()) case final v? when v >= 0) v,
  };
  return set.toList()..sort((a, b) => b.compareTo(a));
}

String formatAlerts(Iterable<int> alerts) =>
    (alerts.toSet().toList()..sort((a, b) => b.compareTo(a))).join(',');

/// A Khartoum wall-clock date and time, kept as a UTC-based [DateTime] so
/// arithmetic never depends on the phone's own time zone.
DateTime wallClock(String isoDate, String hhmm) {
  final d = parseIsoDate(isoDate);
  final (h, m) = parseHhmm(hhmm);
  return DateTime.utc(d.year, d.month, d.day, h, m);
}

/// `HH:mm` → (hour, minute); bad input → (9, 0).
(int, int) parseHhmm(String? s) {
  final p = (s ?? '').split(':');
  if (p.length < 2) return (9, 0);
  final h = int.tryParse(p[0]);
  final m = int.tryParse(p[1]);
  if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
    return (9, 0);
  }
  return (h, m);
}

String formatHhmm(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

/// `YYYY-MM-DDTHH:mm` for a wall-clock [DateTime].
String wallClockIso(DateTime d) =>
    '${isoDate(d)}T${formatHhmm(d.hour, d.minute)}';

/// Parses `YYYY-MM-DDTHH:mm` (null when blank or malformed).
DateTime? parseWallClockIso(String? s) {
  if (s == null || s.length < 16) return null;
  try {
    return wallClock(s.substring(0, 10), s.substring(11, 16));
  } on FormatException {
    return null;
  }
}

/// Khartoum "now" as a wall-clock value (seconds dropped).
DateTime wallClockNow() {
  final n = khartoumNow();
  return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
}

/// The next occurrence of a repeating reminder. Monthly keeps the day of
/// the month, or the last day when the month is shorter (31 Jan → 28/29 Feb).
String? nextOccurrence(String isoDateValue, RepeatRule rule) {
  final d = parseIsoDate(isoDateValue);
  switch (rule) {
    case RepeatRule.none:
      return null;
    case RepeatRule.weekly:
      return isoDate(d.add(const Duration(days: 7)));
    case RepeatRule.monthly:
      final lastDay = DateTime.utc(d.year, d.month + 2, 0).day;
      final day = d.day > lastDay ? lastDay : d.day;
      return isoDate(DateTime.utc(d.year, d.month + 1, day));
  }
}

/// Notification slots for a reminder: (slot, wall-clock time). Slots 0–8
/// are the alert offsets (largest first), slot 9 is the snooze. Past
/// moments (≤ [now]) are left out.
List<(int, DateTime)> plannedAlerts({
  required DateTime due,
  required List<int> offsets,
  required DateTime now,
  DateTime? snoozedUntil,
}) {
  final sorted = (offsets.toSet().toList()..sort((a, b) => b.compareTo(a)))
      .take(9)
      .toList();
  return [
    for (var i = 0; i < sorted.length; i++)
      if (due.subtract(Duration(minutes: sorted[i])) case final t
          when t.isAfter(now))
        (i, t),
    if (snoozedUntil != null && snoozedUntil.isAfter(now)) (9, snoozedUntil),
  ];
}

/// Moments the phone should alert for a reminder due at [due]
/// (wall clock): one per offset, plus [snoozedUntil] when set. Past ones
/// (≤ [now]) are dropped. Sorted earliest first.
List<DateTime> alertTimes({
  required DateTime due,
  required List<int> offsets,
  required DateTime now,
  DateTime? snoozedUntil,
}) {
  final times = <DateTime>{
    for (final o in offsets) due.subtract(Duration(minutes: o)),
    ?snoozedUntil,
  };
  return times.where((t) => t.isAfter(now)).toList()..sort();
}

/// Why a date may be a bad day for a meeting or a payment.
enum DayWarning { none, weekend, holiday }

/// Friday (or any non-working day from Settings) or a holiday.
DayWarning dayWarning(
  String isoDateValue, {
  Set<int> workingDays = defaultWorkingDays,
  Set<String> holidays = const {},
}) {
  if (holidays.contains(isoDateValue)) return DayWarning.holiday;
  final d = parseIsoDate(isoDateValue);
  return workingDays.contains(d.weekday) ? DayWarning.none : DayWarning.weekend;
}

/// List buckets on the Reminders screen.
enum ReminderBucket { overdue, today, upcoming, done }

/// Which bucket an open reminder falls in. Overdue = due time has passed
/// (also earlier today).
ReminderBucket bucketFor({
  required String dueDate,
  required String dueTime,
  required String status,
  required DateTime now,
}) {
  if (status == ReminderStatus.done) return ReminderBucket.done;
  final due = wallClock(dueDate, dueTime);
  if (!due.isAfter(now)) return ReminderBucket.overdue;
  if (dueDate == isoDate(now)) return ReminderBucket.today;
  return ReminderBucket.upcoming;
}

/// Sum of [amounts] per currency, e.g. {SDG: 1500000, USD: 2000}.
/// A missing currency counts as [defaultCurrency].
Map<String, double> totalsByCurrency(
  Iterable<(double?, String?)> amounts, {
  String defaultCurrency = 'SDG',
}) {
  final totals = <String, double>{};
  for (final (amount, currency) in amounts) {
    if (amount == null) continue;
    final c = (currency == null || currency.isEmpty) ? defaultCurrency : currency;
    totals.update(c, (v) => v + amount, ifAbsent: () => amount);
  }
  return totals;
}

/// Notification ids for reminder [seq]: seq × 10 + slot (0–8 for alerts,
/// 9 for a snooze). Stays well inside a 32-bit int.
int notificationId(int seq, int slot) => seq * 10 + slot.clamp(0, 9);

/// The reminder seq a notification id belongs to.
int seqFromNotificationId(int id) => id ~/ 10;

/// Parses an amount typed as `1,250,000`, `1250000.5` or with Arabic-Indic
/// digits (`١٢٥٠`). Blank → null; invalid or negative → NaN.
double? parseAmount(String? input) {
  final t = (input ?? '').trim();
  if (t.isEmpty) return null;
  final b = StringBuffer();
  for (final r in t.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + r - 0x0660);
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + r - 0x06F0);
    } else if (r == 0x066B) {
      b.write('.'); // Arabic decimal separator
    } else if (r == 0x066C || r == 0x2C || r == 0x20 || r == 0xA0) {
      // thousands separators: Arabic ٬ , comma, spaces
    } else {
      b.writeCharCode(r);
    }
  }
  final v = double.tryParse(b.toString());
  if (v == null || v < 0 || v.isNaN || v.isInfinite) return double.nan;
  return v;
}
