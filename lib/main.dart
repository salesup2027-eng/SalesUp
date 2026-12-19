import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'app.dart';
import 'core/theme.dart';
import 'data/daos/settings_dao.dart';
import 'data/db/connection.dart';
import 'data/db/database.dart';
import 'data/providers.dart';
import 'data/repositories/settings_repository.dart';
import 'features/lock/app_lock.dart';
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
    await NotificationService.instance.init();
    await AppLock.instance.load();
    runApp(AppHost(initialDb: db));
  } catch (e) {
    runApp(StartupErrorApp(error: e));
  }
}

/// Owns the open database. A restore closes it, swaps the files and opens
/// it again; the whole app then starts over on the restored data.
class AppHost extends StatefulWidget {
  const AppHost({super.key, required this.initialDb});

  final AppDatabase initialDb;

  @override
  State<AppHost> createState() => _AppHostState();
}

class _AppHostState extends State<AppHost> implements DatabaseHost {
  AppDatabase? _db;
  Object? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _db = widget.initialDb;
  }

  @override
  Future<void> replaceDatabase(Future<void> Function() swap) async {
    final old = _db;
    setState(() => _db = null);
    await WidgetsBinding.instance.endOfFrame;
    await old?.close();
    Object? swapError;
    try {
      await swap();
    } catch (e) {
      swapError = e;
    }
    try {
      final db = await openAppDatabase();
      if (!mounted) return;
      setState(() {
        _db = db;
        _generation++;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (swapError != null) throw swapError;
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return StartupErrorApp(error: _error!);
    final db = _db;
    if (db == null) return const _RestoringApp();
    final notifications = NotificationService.instance;
    final settings = SettingsRepository(SettingsDao(db));
    return ProviderScope(
      key: ValueKey(_generation),
      overrides: [
        databaseProvider.overrideWithValue(db),
        databaseHostProvider.overrideWithValue(this),
        if (notifications.isReady)
          reminderSchedulerProvider.overrideWithValue(LocalReminderScheduler(
            notifications.plugin,
            () async => (await settings.get()).language,
          )),
      ],
      child: const SalesUpApp(),
    );
  }
}

/// Shown for the moment the database is closed during a restore.
class _RestoringApp extends StatelessWidget {
  const _RestoringApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        home: const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
}
