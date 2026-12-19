import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/ledger.dart';
import 'package:salesup/data/daos/ledger_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Builds a 0.7.0 (schema 3) database file from test/fixtures/schema_v3.sql
/// (dumped from v15), with data in every table, then opens it with 0.8.0.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('salesup_mig4'));
  tearDown(() => dir.deleteSync(recursive: true));

  File v3File() {
    final file = File('${dir.path}/v3.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute(File('test/fixtures/schema_v3.sql').readAsStringSync());
    const ts = '2026-12-01T00:00:00Z';
    raw.execute('''
INSERT INTO lookups (id, created_at, updated_at, device_id, type, code, label_en, label_ar, sort, active, is_system)
VALUES ('st-open', '$ts', '$ts', 'd', 'status', 'OPEN', 'Open', 'مفتوح', 1, 1, 1),
       ('cat-gen', '$ts', '$ts', 'd', 'category', 'GENSETS', 'Gensets', 'مولدات', 1, 1, 0);
INSERT INTO settings (key, value, updated_at, device_id)
VALUES ('device_id', 'dev-1', '$ts', 'dev-1'), ('last_backup_at', '', '$ts', 'dev-1');
INSERT INTO customers (id, created_at, updated_at, device_id, code, name, phone, notes)
VALUES ('c1', '$ts', '$ts', 'd', 'C-0001', 'Port Sudan Power', '+249912345678', 'keep me');
INSERT INTO interactions (id, created_at, updated_at, device_id, log_no, customer_id, occurred_on, status_id)
VALUES ('i1', '$ts', '$ts', 'd', 1, 'c1', '2026-12-01', 'st-open');
INSERT INTO reminders (id, created_at, updated_at, device_id, seq, customer_id, kind, due_date, due_time, amount, currency)
VALUES ('r1', '$ts', '$ts', 'd', 1, 'c1', 'PAYMENT', '2026-12-20', '09:00', 250000, 'SDG');
INSERT INTO products (id, created_at, updated_at, device_id, code, name, category_id, active)
VALUES ('p1', '$ts', '$ts', 'd', 'P-0001', 'Perkins 100 kVA', 'cat-gen', 1);
INSERT INTO customer_products (id, created_at, updated_at, device_id, customer_id, product_id, relation, qty, serial_no)
VALUES ('cp1', '$ts', '$ts', 'd', 'c1', 'p1', 'owned', 1, 'PK-1');
''');
    raw.execute('PRAGMA user_version = 3');
    raw.close();
    return file;
  }

  test('3 → 4 keeps all data and adds the ledger, rates and payment methods',
      () async {
    final db = AppDatabase(NativeDatabase(v3File()));
    final c = await db.select(db.customers).getSingle();
    expect(c.name, 'Port Sudan Power');
    expect(c.notes, 'keep me');
    expect(await db.select(db.interactions).get(), hasLength(1));
    expect((await db.select(db.reminders).getSingle()).amount, 250000);
    expect(await db.select(db.products).get(), hasLength(1));
    expect((await db.select(db.customerProducts).getSingle()).serialNo, 'PK-1');

    final methods = await LookupsDao(db).getByType(LookupTypes.paymentMethod);
    expect(methods.map((m) => m.code),
        ['CASH', 'BANKAK', 'FAWRY', 'BANK_TRANSFER', 'CHEQUE', 'OTHER']);

    final dao = LedgerDao(db);
    final e = await dao.insert(const LedgerDraft(
        customerId: 'c1',
        kind: LedgerKind.invoice,
        entryDate: '2026-12-01',
        amount: 1000,
        currency: 'SDG'));
    expect(e.code, 'L-0001');
    await dao.addRate('2026-12-19', 2500);
    expect((await dao.currentRate())!.sdgPerUsd, 2500);

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 4);
    await db.close();
  });
}
