import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/reminders.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../data/repositories/reminder_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import 'reminder_text.dart';

/// Notification action ids.
abstract final class ReminderActions {
  static const done = 'done';
  static const snooze = 'snooze';
}

/// Payload prefix: `reminder:<id>`.
const reminderPayloadPrefix = 'reminder:';

/// Android notifications for reminders. Fully offline: alarms are set on
/// the phone itself, in Africa/Khartoum time.
class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler(this._plugin, this._language);

  final FlutterLocalNotificationsPlugin _plugin;

  /// Current app language code ('en' / 'ar').
  final Future<String> Function() _language;

  /// Android allows ~500 alarms per app; stay well below.
  static const maxScheduled = 400;
  static const channelId = 'salesup_reminders';

  late final tz.Location _khartoum = tz.getLocation('Africa/Khartoum');
  AndroidScheduleMode? _mode;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  Future<AndroidScheduleMode> _scheduleMode() async {
    if (_mode != null) return _mode!;
    var exact = false;
    try {
      exact = await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      exact = false;
    }
    return _mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
  }

  NotificationDetails _details(AppLocalizations l) => NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          l.remindersChannel,
          channelDescription: l.remindersChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          actions: [
            AndroidNotificationAction(ReminderActions.done, l.markDone,
                showsUserInterface: true),
            AndroidNotificationAction(ReminderActions.snooze, l.snoozeOneHour,
                showsUserInterface: true),
          ],
        ),
      );

  Future<void> _scheduleOne(ReminderListItem item, AppLocalizations l,
      AndroidScheduleMode mode, DateTime now) async {
    final r = item.reminder;
    final slots = plannedAlerts(
      due: item.due,
      offsets: parseAlerts(r.alerts),
      now: now,
      snoozedUntil: parseWallClockIso(r.snoozedUntil),
    );
    final title = reminderTitle(l, item);
    final body = reminderBody(l, item, DateFormat.yMMMEd(l.localeName));
    for (final (slot, t) in slots) {
      await _plugin.zonedSchedule(
        id: notificationId(r.seq, slot),
        scheduledDate: tz.TZDateTime(
            _khartoum, t.year, t.month, t.day, t.hour, t.minute),
        notificationDetails: _details(l),
        androidScheduleMode: mode,
        title: title,
        body: body,
        payload: '$reminderPayloadPrefix${r.id}',
      );
    }
  }

  @override
  Future<void> schedule(ReminderListItem item) async {
    try {
      await cancel(item.reminder.seq);
      final l = lookupAppLocalizations(Locale(await _language()));
      await _scheduleOne(item, l, await _scheduleMode(), wallClockNow());
    } catch (e) {
      debugPrint('Reminder schedule failed: $e');
    }
  }

  @override
  Future<void> cancel(int seq) async {
    for (var slot = 0; slot <= 9; slot++) {
      await _plugin.cancel(id: notificationId(seq, slot));
    }
  }

  @override
  Future<void> syncAll(List<ReminderListItem> open) async {
    try {
      await _plugin.cancelAllPendingNotifications();
      final l = lookupAppLocalizations(Locale(await _language()));
      final mode = await _scheduleMode();
      final now = wallClockNow();
      var count = 0;
      for (final item in open) {
        if (count >= maxScheduled) break;
        await _scheduleOne(item, l, mode, now);
        count += parseAlerts(item.reminder.alerts).length + 1;
      }
    } catch (e) {
      debugPrint('Reminder sync failed: $e');
    }
  }
}

/// Owns the plugin: set-up, permission and taps on notifications.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  final _responses = StreamController<NotificationResponse>.broadcast();
  NotificationResponse? _launchResponse;
  bool _ready = false;

  bool get isReady => _ready;

  /// Taps and action buttons while the app runs.
  Stream<NotificationResponse> get responses => _responses.stream;

  /// The tap that opened the app, once (then null).
  NotificationResponse? takeLaunchResponse() {
    final r = _launchResponse;
    _launchResponse = null;
    return r;
  }

  Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
        onDidReceiveNotificationResponse: _responses.add,
      );
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _launchResponse = launch!.notificationResponse;
      }
      _ready = true;
    } catch (e) {
      debugPrint('Notifications unavailable: $e');
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// Android 13+: asks once for permission to show notifications.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      return await _android?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> areEnabled() async {
    if (!_ready) return false;
    try {
      return await _android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows a notification now (Settings › Test notification).
  Future<void> showTest(AppLocalizations l) async {
    if (!_ready) return;
    await plugin.show(
      id: 1,
      title: l.testNotificationTitle,
      body: l.testNotificationBody,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          LocalReminderScheduler.channelId,
          l.remindersChannel,
          channelDescription: l.remindersChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}
