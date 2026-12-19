import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/clock.dart';
import '../../../core/contact_actions.dart';
import '../../../core/reminders.dart';
import '../../../core/router.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Done, with Undo. A repeating reminder gets its next date at once.
Future<void> markReminderDone(
    BuildContext context, WidgetRef ref, ReminderListItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(reminderRepositoryProvider);
  final next = await repo.markDone(item.reminder.id);
  messenger.showSnackBar(SnackBar(
    content: Text(next == null
        ? l.reminderDone
        : l.reminderDoneNext(next.dueDate)),
    action: SnackBarAction(
      label: l.undo,
      onPressed: () => repo.reopen(item.reminder.id, createdNextId: next?.id),
    ),
  ));
}

/// Snooze choices: 1 hour, 3 hours, tomorrow at the reminder time setting.
Future<void> snoozeReminder(
    BuildContext context, WidgetRef ref, ReminderListItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final settings = ref.read(settingsProvider).value;
  final (h, m) = parseHhmm(settings?.reminderTime);
  final now = wallClockNow();
  final tomorrow = DateTime.utc(now.year, now.month, now.day + 1, h, m);
  final choices = <(String, DateTime)>[
    (l.snoozeOneHour, now.add(const Duration(hours: 1))),
    (l.snoozeThreeHours, now.add(const Duration(hours: 3))),
    (l.snoozeTomorrow(formatHhmm(h, m)), tomorrow),
  ];
  final picked = await showModalBottomSheet<DateTime>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(l.snooze, style: Theme.of(ctx).textTheme.titleLarge),
          ),
          for (final (label, time) in choices)
            ListTile(
              minTileHeight: 56,
              leading: const Icon(Icons.snooze),
              title: Text(label),
              onTap: () => Navigator.of(ctx).pop(time),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (picked == null) return;
  await ref.read(reminderRepositoryProvider).snoozeUntil(item.reminder.id, picked);
  messenger.showSnackBar(
      SnackBar(content: Text(l.snoozedUntil(wallClockIso(picked).replaceAll('T', ' ')))));
}

/// Picks a date and a time (Khartoum wall clock). Null when cancelled.
Future<(String, String)?> pickDateTime(
  BuildContext context, {
  required String date,
  required String time,
}) async {
  final d = parseIsoDate(date);
  final pickedDate = await showDatePicker(
    context: context,
    initialDate: DateTime(d.year, d.month, d.day),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  if (pickedDate == null || !context.mounted) return null;
  final (h, m) = parseHhmm(time);
  final pickedTime = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: h, minute: m),
  );
  if (pickedTime == null) return null;
  return (isoDate(pickedDate), formatHhmm(pickedTime.hour, pickedTime.minute));
}

Future<void> rescheduleReminder(
    BuildContext context, WidgetRef ref, ReminderListItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final picked = await pickDateTime(context,
      date: item.reminder.dueDate, time: item.reminder.dueTime);
  if (picked == null) return;
  await ref
      .read(reminderRepositoryProvider)
      .reschedule(item.reminder.id, picked.$1, picked.$2);
  messenger.showSnackBar(
      SnackBar(content: Text(l.rescheduledTo('${picked.$1} ${picked.$2}'))));
}

Future<void> deleteReminder(
    BuildContext context, WidgetRef ref, ReminderListItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(reminderRepositoryProvider);
  await repo.delete(item.reminder.id);
  messenger.showSnackBar(SnackBar(
    content: Text(l.reminderDeleted),
    action: SnackBarAction(
        label: l.undo, onPressed: () => repo.restore(item.reminder.id)),
  ));
}

/// The number WhatsApp should open: the WhatsApp number, else the phone.
String? whatsAppNumberOf(ReminderListItem item) =>
    (item.customerWhatsapp?.isNotEmpty ?? false)
        ? item.customerWhatsapp
        : item.customerPhone;

enum ReminderMenu {
  recordPayment,
  done,
  snooze,
  reschedule,
  call,
  whatsapp,
  delete,
}

/// An open payment reminder for a customer can be collected into the
/// customer's ledger.
bool canRecordPayment(ReminderListItem item) =>
    !item.isDone &&
    item.reminder.kind == ReminderKind.payment.code &&
    item.reminder.customerId != null;

/// Opens the ledger payment form pre-filled from [item]; saving it marks
/// the reminder Done.
Future<void> recordReminderPayment(
    BuildContext context, ReminderListItem item) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final result = await context
      .push<String>(Routes.newLedgerEntry(reminderId: item.reminder.id));
  if (result != null) {
    messenger.showSnackBar(SnackBar(content: Text(l.paymentRecorded)));
  }
}

/// The ⋮ menu on a reminder row.
class ReminderMenuButton extends ConsumerWidget {
  const ReminderMenuButton({super.key, required this.item});

  final ReminderListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final hasPhone = item.customerPhone != null || item.customerWhatsapp != null;
    return PopupMenuButton<ReminderMenu>(
      tooltip: l.moreActions,
      onSelected: (v) => switch (v) {
        ReminderMenu.recordPayment => recordReminderPayment(context, item),
        ReminderMenu.done => markReminderDone(context, ref, item),
        ReminderMenu.snooze => snoozeReminder(context, ref, item),
        ReminderMenu.reschedule => rescheduleReminder(context, ref, item),
        ReminderMenu.call => callPhone(context, item.customerPhone),
        ReminderMenu.whatsapp => openWhatsApp(context, whatsAppNumberOf(item)),
        ReminderMenu.delete => deleteReminder(context, ref, item),
      },
      itemBuilder: (ctx) => [
        if (canRecordPayment(item))
          PopupMenuItem(
              value: ReminderMenu.recordPayment,
              child: ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: Text(l.recordPayment))),
        if (!item.isDone) ...[
          PopupMenuItem(
              value: ReminderMenu.done,
              child: ListTile(
                  leading: const Icon(Icons.check_circle_outline),
                  title: Text(l.markDone))),
          PopupMenuItem(
              value: ReminderMenu.snooze,
              child: ListTile(
                  leading: const Icon(Icons.snooze), title: Text(l.snooze))),
        ],
        PopupMenuItem(
            value: ReminderMenu.reschedule,
            child: ListTile(
                leading: const Icon(Icons.edit_calendar_outlined),
                title: Text(l.reschedule))),
        if (hasPhone && item.customerPhone != null)
          PopupMenuItem(
              value: ReminderMenu.call,
              child: ListTile(
                  leading: const Icon(Icons.call_outlined),
                  title: Text(l.callAction))),
        if (hasPhone)
          PopupMenuItem(
              value: ReminderMenu.whatsapp,
              child: ListTile(
                  leading: const Icon(Icons.chat_outlined),
                  title: Text(l.whatsAppAction))),
        PopupMenuItem(
            value: ReminderMenu.delete,
            child: ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l.delete))),
      ],
    );
  }
}
