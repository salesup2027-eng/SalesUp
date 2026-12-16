import 'clock.dart';

/// Follow-up log rules shared by the database layer, the screens and the
/// tests (docs/01 Follow-Up Log, column R).

/// Excel Log R: "OVERDUE" when the next follow-up is set, the status is not
/// Closed and the next follow-up is before [refDate] (`YYYY-MM-DD`; today on
/// the log, the report date on reports).
bool isFollowUpOverdue({
  required String? nextFollowUp,
  required String? statusCode,
  required String refDate,
}) =>
    nextFollowUp != null &&
    nextFollowUp.isNotEmpty &&
    statusCode != 'CLOSED' &&
    nextFollowUp.compareTo(refDate) < 0;

/// Quick next-follow-up chips on the interaction form.
enum FollowUpShortcut { plus1d, plus3d, plus1w }

/// Date for [shortcut], counted from [from] (`YYYY-MM-DD`). Weekends are not
/// skipped: the date is exactly what the chip says, and the user can change
/// it with the date picker.
String followUpShortcutDate(FollowUpShortcut shortcut, String from) {
  final d = parseIsoDate(from);
  final days = switch (shortcut) {
    FollowUpShortcut.plus1d => 1,
    FollowUpShortcut.plus3d => 3,
    FollowUpShortcut.plus1w => 7,
  };
  return isoDate(d.add(Duration(days: days)));
}

/// Reminder date-time for a next follow-up (`YYYY-MM-DDTHH:MM`), using the
/// reminder time setting (default 09:00). Null when there is no follow-up.
String? reminderAtFor(String? nextFollowUp, String reminderTime) {
  if (nextFollowUp == null || nextFollowUp.isEmpty) return null;
  final t = normalizeTime(reminderTime) ?? '09:00';
  return '${nextFollowUp.substring(0, 10)}T$t';
}

/// `H:M` / `HH:MM` → `HH:MM`, or null when it is not a valid time.
String? normalizeTime(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(\d{1,2}):(\d{2})\s*$').firstMatch(s);
  if (m == null) return null;
  final h = int.parse(m.group(1)!);
  final min = int.parse(m.group(2)!);
  if (h > 23 || min > 59) return null;
  return '${h.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

/// Current Khartoum time as `HH:MM`.
String nowTimeHm() {
  final n = khartoumNow();
  return '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
}

/// Appends dictated [words] to [base] with one space between them.
String appendDictation(String base, String words) {
  final w = words.trim();
  if (w.isEmpty) return base;
  if (base.trim().isEmpty) return w;
  final sep = RegExp(r'\s$').hasMatch(base) ? '' : ' ';
  return '$base$sep$w';
}

/// `m:ss` for a recording or playback position.
String formatDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final m = total ~/ 60;
  final s = total % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}
