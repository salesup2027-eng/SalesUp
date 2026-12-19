import 'package:drift/drift.dart';

// Used by the generated database.g.dart (column client defaults).
import '../../core/clock.dart';
import '../../core/ids.dart';

import 'migrations.dart';
import 'seed.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Lookups,
    Customers,
    Interactions,
    Reminders,
    Products,
    CustomerProducts,
    LedgerEntries,
    ExchangeRates,
    Attachments,
    Holidays,
    Staff,
    AppSettings,
  ],
  include: {'views.drift'},
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDatabase(this);
        },
        onUpgrade: (m, from, to) async {
          // Every step only adds; existing rows are kept as they are.
          if (from < 2) {
            await migrateToV2(this, m);
          }
          if (from < 3) {
            await migrateToV3(this, m);
          }
          if (from < 4) {
            await migrateToV4(this, m);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await loadDeviceId(this);
        },
      );
}
