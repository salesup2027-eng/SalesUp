import 'package:intl/intl.dart';

import '../../../core/reminders.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../l10n/gen/app_localizations.dart';

final _amountFormat = NumberFormat('#,##0.##', 'en');

/// `1,250,000 SDG` (Western digits, like the rest of the app).
String formatAmount(double amount, String? currency) =>
    ltr('${_amountFormat.format(amount)} ${currency ?? ''}'.trim());

/// Totals per currency on one line: `1,250,000 SDG · 2,000 USD`.
String formatTotals(Map<String, double> totals) => totals.isEmpty
    ? formatAmount(0, null)
    : totals.entries.map((e) => formatAmount(e.value, e.key)).join(' · ');

String reminderKindLabel(AppLocalizations l, ReminderKind k) => switch (k) {
      ReminderKind.meeting => l.reminderMeeting,
      ReminderKind.payment => l.reminderPayment,
      ReminderKind.call => l.reminderCall,
    };

String repeatLabel(AppLocalizations l, RepeatRule r) => switch (r) {
      RepeatRule.none => l.repeatNone,
      RepeatRule.weekly => l.repeatWeekly,
      RepeatRule.monthly => l.repeatMonthly,
    };

/// "At the time", "15 minutes before", "1 hour before", "1 day before" …
String alertLabel(AppLocalizations l, int minutes) {
  if (minutes == 0) return l.alertAtTime;
  if (minutes % 1440 == 0) return l.alertDaysBefore(minutes ~/ 1440);
  if (minutes % 60 == 0) return l.alertHoursBefore(minutes ~/ 60);
  return l.alertMinutesBefore(minutes);
}

/// Notification / list title: "Payment due · Ahmed Ali".
String reminderTitle(AppLocalizations l, ReminderListItem item) {
  final kind = reminderKindLabel(l, item.kind);
  final who = item.customerName ?? item.reminder.title;
  return who == null || who.isEmpty ? kind : '$kind · $who';
}

/// Notification body: date and time, then amount / place / subject.
String reminderBody(
    AppLocalizations l, ReminderListItem item, DateFormat dateFormat) {
  final r = item.reminder;
  final parts = <String>[
    '${dateFormat.format(item.due)} ${ltr(r.dueTime)}',
    if (r.amount != null) formatAmount(r.amount!, r.currency),
    if (r.location != null) r.location!,
    if (r.title != null && item.customerName != null) r.title!,
    if (r.notes != null && r.title == null) r.notes!,
  ];
  return parts.join(' · ');
}
