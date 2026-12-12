import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import 'daos/customers_dao.dart';
import 'daos/lookups_dao.dart';
import 'daos/settings_dao.dart';
import 'db/database.dart';
import 'repositories/customer_repository.dart';
import 'repositories/settings_repository.dart';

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

final settingsRepositoryProvider = Provider<SettingsRepository>(
    (ref) => SettingsRepository(ref.watch(settingsDaoProvider)));
final customerRepositoryProvider = Provider<CustomerRepository>((ref) =>
    CustomerRepository(
        ref.watch(customersDaoProvider), ref.watch(settingsRepositoryProvider)));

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
