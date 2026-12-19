import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import '../core/reminders.dart';
import 'daos/customers_dao.dart';
import 'daos/interactions_dao.dart';
import 'daos/ledger_dao.dart';
import 'daos/lookups_dao.dart';
import 'daos/products_dao.dart';
import 'daos/reminders_dao.dart';
import 'daos/settings_dao.dart';
import 'db/database.dart';
import 'repositories/customer_repository.dart';
import 'repositories/interaction_repository.dart';
import 'repositories/reminder_repository.dart';
import 'repositories/settings_repository.dart';

/// Closes the database, runs a file swap (restore) and opens it again.
abstract class DatabaseHost {
  Future<void> replaceDatabase(Future<void> Function() swap);
}

/// Overridden in main() by the app host. Not available in tests.
final databaseHostProvider = Provider<DatabaseHost>(
  (ref) => throw UnimplementedError('databaseHostProvider must be overridden'),
);

/// Overridden in main() with the opened, encrypted database.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

final settingsDaoProvider =
    Provider<SettingsDao>((ref) => SettingsDao(ref.watch(databaseProvider)));
final lookupsDaoProvider =
    Provider<LookupsDao>((ref) => LookupsDao(ref.watch(databaseProvider)));
final customersDaoProvider =
    Provider<CustomersDao>((ref) => CustomersDao(ref.watch(databaseProvider)));

final productsDaoProvider =
    Provider<ProductsDao>((ref) => ProductsDao(ref.watch(databaseProvider)));

final ledgerDaoProvider =
    Provider<LedgerDao>((ref) => LedgerDao(ref.watch(databaseProvider)));

final interactionsDaoProvider = Provider<InteractionsDao>(
    (ref) => InteractionsDao(ref.watch(databaseProvider)));

final settingsRepositoryProvider = Provider<SettingsRepository>(
    (ref) => SettingsRepository(ref.watch(settingsDaoProvider)));
final customerRepositoryProvider = Provider<CustomerRepository>((ref) =>
    CustomerRepository(
        ref.watch(customersDaoProvider), ref.watch(settingsRepositoryProvider)));

final interactionRepositoryProvider = Provider<InteractionRepository>((ref) =>
    InteractionRepository(ref.watch(interactionsDaoProvider),
        ref.watch(settingsRepositoryProvider)));

final remindersDaoProvider =
    Provider<RemindersDao>((ref) => RemindersDao(ref.watch(databaseProvider)));

/// Puts reminder alerts on the phone. Overridden in main() with the
/// Android notifications scheduler; does nothing in tests.
final reminderSchedulerProvider =
    Provider<ReminderScheduler>((ref) => const NoopReminderScheduler());

final reminderRepositoryProvider = Provider<ReminderRepository>((ref) =>
    ReminderRepository(ref.watch(remindersDaoProvider),
        ref.watch(reminderSchedulerProvider)));

/// Khartoum wall clock, refreshed every minute (overdue moves on its own).
final minuteClockProvider = StreamProvider<DateTime>((ref) async* {
  yield wallClockNow();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => wallClockNow());
});

/// Every item of a list, hidden ones included (Settings list editor).
final allLookupsProvider = StreamProvider.family<List<Lookup>, String>(
    (ref, type) => ref.watch(lookupsDaoProvider).watchAllOfType(type));

final settingsProvider = StreamProvider<AppSettingsData>(
    (ref) => ref.watch(settingsRepositoryProvider).watch());

final lookupsProvider = StreamProvider.family<List<Lookup>, String>(
    (ref, type) => ref.watch(lookupsDaoProvider).watchByType(type));

/// Today's business date (Africa/Khartoum), `YYYY-MM-DD`.
final todayProvider = Provider<String>((ref) => todayIso());

/// Active cipher name (e.g. "chacha20"), or null if the DB is not encrypted.
final cipherProvider = FutureProvider<String?>((ref) async {
  final db = ref.watch(databaseProvider);
  final row = await db.customSelect('PRAGMA cipher').getSingleOrNull();
  if (row == null || row.data.isEmpty) return null;
  return '${row.data.values.first}';
});
