import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'app.dart';
import 'data/daos/settings_dao.dart';
import 'data/db/connection.dart';
import 'data/providers.dart';
import 'data/repositories/settings_repository.dart';
import 'features/reminders/notifications/reminder_notifications.dart';

/// Arabic screens use Western digits (0-9) for dates and numbers alike, so
/// they match phone numbers, codes and Excel/PDF exports. Flip this (or turn
/// it into a setting) to show Arabic-Indic digits instead.
const arabicNativeDigits = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DateFormat.useNativeDigitsByDefaultFor('ar', arabicNativeDigits);
  try {
    final db = await openAppDatabase();
    final notifications = NotificationService.instance;
    await notifications.init();
    final settings = SettingsRepository(SettingsDao(db));
    final overrides = [
      databaseProvider.overrideWithValue(db),
      if (notifications.isReady)
        reminderSchedulerProvider.overrideWithValue(LocalReminderScheduler(
          notifications.plugin,
          () async => (await settings.get()).language,
        )),
    ];
    runApp(ProviderScope(
      overrides: overrides,
      child: const SalesUpApp(),
    ));
  } catch (e) {
    runApp(StartupErrorApp(error: e));
  }
}
