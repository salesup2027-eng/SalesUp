import 'package:drift/drift.dart';

// Used by the generated database.g.dart (column client defaults).
import '../../core/clock.dart';
import '../../core/ids.dart';

import 'seed.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Lookups,
    Customers,
    Interactions,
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
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedDatabase(this);
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await loadDeviceId(this);
        },
      );
}
