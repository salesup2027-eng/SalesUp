import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/router.dart';
import '../../../data/providers.dart';
import '../../backup/backup_reminder.dart';
import 'reminder_notifications.dart';

/// Handles taps on reminder notifications (open the reminder) and their
/// Done / Snooze buttons. Also re-creates all alerts once at start-up, so
/// the phone always matches the database (after a restore or an update).
class ReminderNotificationListener extends ConsumerStatefulWidget {
  const ReminderNotificationListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ReminderNotificationListener> createState() =>
      _ReminderNotificationListenerState();
}

class _ReminderNotificationListenerState
    extends ConsumerState<ReminderNotificationListener> {
  StreamSubscription<NotificationResponse>? _sub;

  @override
  void initState() {
    super.initState();
    final service = NotificationService.instance;
    if (!service.isReady) return;
    _sub = service.responses.listen(_handle);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(reminderRepositoryProvider).syncNotifications();
      await scheduleBackupReminder(
          await ref.read(settingsRepositoryProvider).get());
      final launch = service.takeLaunchResponse();
      if (launch != null) await _handle(launch);
    });
  }

  Future<void> _handle(NotificationResponse response) async {
    final payload = response.payload ?? '';
    if (payload == backupPayload) {
      ref.read(routerProvider).push(Routes.backup);
      return;
    }
    if (!payload.startsWith(reminderPayloadPrefix)) return;
    final id = payload.substring(reminderPayloadPrefix.length);
    final repo = ref.read(reminderRepositoryProvider);
    switch (response.actionId) {
      case ReminderActions.done:
        await repo.markDone(id);
      case ReminderActions.snooze:
        await repo.snooze(id, const Duration(hours: 1));
      default:
        final item = await repo.getItem(id);
        if (item == null || item.reminder.deletedAt != null) return;
        ref.read(routerProvider).push(Routes.reminder(id));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
