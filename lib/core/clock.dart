/// Business clock. Africa/Khartoum is UTC+2 all year (no daylight saving),
/// so "today" is computed from UTC + 2h regardless of the phone's time zone.
const Duration khartoumOffset = Duration(hours: 2);

DateTime khartoumNow() => DateTime.now().toUtc().add(khartoumOffset);

String _two(int v) => v.toString().padLeft(2, '0');

/// `YYYY-MM-DD` for the calendar date of [d] (time part ignored).
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// Today's business date in Africa/Khartoum as `YYYY-MM-DD`.
String todayIso() => isoDate(khartoumNow());

/// Audit timestamp (created_at / updated_at / deleted_at), UTC ISO-8601.
String nowUtcIso() => DateTime.now().toUtc().toIso8601String();

/// Parses `YYYY-MM-DD` (extra characters after the day are ignored) to a
/// UTC midnight [DateTime], which keeps day arithmetic free of DST issues.
DateTime parseIsoDate(String s) {
  final p = s.split('-');
  return DateTime.utc(
    int.parse(p[0]),
    int.parse(p[1]),
    int.parse(p[2].substring(0, 2)),
  );
}

DateTime dateOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);
