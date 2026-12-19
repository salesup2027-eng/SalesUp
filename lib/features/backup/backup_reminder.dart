import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/reminders.dart';
import '../../data/repositories/settings_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../reminders/notifications/reminder_notifications.dart';

/// Notification id of the weekly backup reminder (reminder ids start at 10).
const backupNotificationId = 5;

/// Payload of the backup reminder: a tap opens Settings › Backup.
const backupPayload = 'backup';

/// The next [weekday] (DateTime.monday … sunday) at [hhmm], Khartoum wall
/// clock, strictly after [now].
DateTime nextWeekly(DateTime now, int weekday, String hhmm) {
  final (h, m) = parseHhmm(hhmm);
  var d = DateTime.utc(now.year, now.month, now.day, h, m);
  d = d.add(Duration(days: (weekday - d.weekday) % 7));
  if (!d.isAfter(now)) d = d.add(const Duration(days: 7));
  return d;
}

/// Puts the weekly "Time to back up" notification on the phone, or takes
/// it off. Must run after reminders are synced (that clears all alerts).
Future<void> scheduleBackupReminder(AppSettingsData settings) async {
  final service = NotificationService.instance;
  if (!service.isReady) return;
  final plugin = service.plugin;
  try {
    await plugin.cancel(id: backupNotificationId);
    if (!settings.backupReminderEnabled) return;
    final l = lookupAppLocalizations(Locale(settings.language));
    final t = nextWeekly(
        wallClockNow(), settings.backupReminderDay, settings.backupReminderTime);
    final khartoum = tz.getLocation('Africa/Khartoum');
    await plugin.zonedSchedule(
      id: backupNotificationId,
      scheduledDate:
          tz.TZDateTime(khartoum, t.year, t.month, t.day, t.hour, t.minute),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          LocalReminderScheduler.channelId,
          l.remindersChannel,
          channelDescription: l.remindersChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      title: l.backupReminderTitle,
      body: l.backupReminderBody,
      payload: backupPayload,
    );
  } catch (e) {
    debugPrint('Backup reminder failed: $e');
  }
}
