import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Builds a 0.4.x (schema 1) database file from test/fixtures/schema_v1.sql
/// with one customer and one follow-up, then opens it with the new app.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('salesup_mig'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('1 → 3 keeps every customer and follow-up and adds the new parts',
      () async {
    final file = File('${dir.path}/v1.db');
    final raw = sqlite.sqlite3.open(file.path);
    final schema = File('test/fixtures/schema_v1.sql').readAsStringSync();
    raw.execute(schema);
    const ts = '2026-12-01T00:00:00Z';
    raw.execute('''
INSERT INTO lookups (id, created_at, updated_at, device_id, type, code, label_en, label_ar, sort)
VALUES ('cat-gen', '$ts', '$ts', 'd', 'category', 'GENSETS', 'Gensets', 'مولدات', 1),
       ('st-open', '$ts', '$ts', 'd', 'status', 'OPEN', 'Open', 'مفتوح', 1);
INSERT INTO settings (key, value, updated_at, device_id)
VALUES ('device_id', 'dev-1', '$ts', 'dev-1');
INSERT INTO customers (id, created_at, updated_at, device_id, code, name, phone, category_id, notes)
VALUES ('c1', '$ts', '$ts', 'd', 'C-0001', 'Old Customer', '+249912345678', 'cat-gen', 'keep me');
INSERT INTO interactions (id, created_at, updated_at, device_id, log_no, customer_id, occurred_on, status_id)
VALUES ('i1', '$ts', '$ts', 'd', 1, 'c1', '2026-12-01', 'st-open');
''');
    raw.execute('PRAGMA user_version = 1');
    raw.close();

    final db = AppDatabase(NativeDatabase(file));
    final customers = await db.select(db.customers).get();
    expect(customers, hasLength(1));
    final c = customers.single;
    expect(c.name, 'Old Customer');
    expect(c.notes, 'keep me');
    expect(c.phone, '+249912345678');
    expect(c.productIds, 'cat-gen'); // category became product interest
    expect(c.classId, isNull);
    expect(await db.select(db.interactions).get(), hasLength(1));

    final lookups = LookupsDao(db);
    expect((await lookups.getByType(LookupTypes.customerClass)).length, 3);
    expect((await lookups.getByType(LookupTypes.customerType)).length, 4);
    expect(
        (await lookups.getByType(LookupTypes.customerStatus))
            .map((x) => x.labelEn),
        ['Prospect', 'Closing deal', 'Regular customer', 'Inactive', 'Lost']);

    // The reminders table works.
    await db.into(db.reminders).insert(RemindersCompanion.insert(
        seq: 1, kind: 'PAYMENT', dueDate: '2026-12-20', dueTime: '09:00'));
    expect(await db.select(db.reminders).get(), hasLength(1));

    // Opening with the current app migrates all the way to the newest
    // schema (4 since 0.8.0).
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 4);
    await db.close();
  });
}
