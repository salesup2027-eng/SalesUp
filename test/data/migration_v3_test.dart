import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/products_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Builds a 0.5.x (schema 2) database file from test/fixtures/schema_v2.sql
/// with customers, a follow-up and a reminder, then opens it with 0.6.0.
void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('salesup_mig3'));
  tearDown(() => dir.deleteSync(recursive: true));

  File v2File({String leadLabel = 'Lead'}) {
    final file = File('${dir.path}/v2.db');
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute(File('test/fixtures/schema_v2.sql').readAsStringSync());
    const ts = '2026-12-01T00:00:00Z';
    raw.execute('''
INSERT INTO lookups (id, created_at, updated_at, device_id, type, code, label_en, label_ar, sort, active, is_system)
VALUES ('cat-gen', '$ts', '$ts', 'd', 'category', 'GENSETS', 'Gensets', 'مولدات', 1, 1, 0),
       ('st-open', '$ts', '$ts', 'd', 'status', 'OPEN', 'Open', 'مفتوح', 1, 1, 1),
       ('cs-lead', '$ts', '$ts', 'd', 'customer_status', 'LEAD', '$leadLabel', 'عميل محتمل', 1, 1, 1),
       ('cs-active', '$ts', '$ts', 'd', 'customer_status', 'ACTIVE', 'Active', 'نشط', 2, 1, 1),
       ('cs-inactive', '$ts', '$ts', 'd', 'customer_status', 'INACTIVE', 'Inactive', 'غير نشط', 3, 1, 0),
       ('cs-lost', '$ts', '$ts', 'd', 'customer_status', 'LOST', 'Lost', 'مفقود', 4, 1, 0);
INSERT INTO settings (key, value, updated_at, device_id)
VALUES ('device_id', 'dev-1', '$ts', 'dev-1');
INSERT INTO customers (id, created_at, updated_at, device_id, code, name, phone, category_id, status_id, product_ids, notes)
VALUES ('c1', '$ts', '$ts', 'd', 'C-0001', 'Lead Customer', '+249912345678', 'cat-gen', 'cs-lead', 'cat-gen', 'keep me'),
       ('c2', '$ts', '$ts', 'd', 'C-0002', 'Active Customer', '+249912345679', NULL, 'cs-active', NULL, NULL);
INSERT INTO interactions (id, created_at, updated_at, device_id, log_no, customer_id, occurred_on, status_id)
VALUES ('i1', '$ts', '$ts', 'd', 1, 'c1', '2026-12-01', 'st-open');
INSERT INTO reminders (id, created_at, updated_at, device_id, seq, customer_id, kind, due_date, due_time)
VALUES ('r1', '$ts', '$ts', 'd', 1, 'c2', 'PAYMENT', '2026-12-20', '09:00');
''');
    raw.execute('PRAGMA user_version = 2');
    raw.close();
    return file;
  }

  test('2 → 3 keeps all data, renames statuses, adds Closing deal and '
      'the product tables', () async {
    final db = AppDatabase(NativeDatabase(v2File()));
    final customers = await (db.select(db.customers)
          ..orderBy([(c) => OrderingTerm.asc(c.code)]))
        .get();
    expect(customers.map((c) => c.name), ['Lead Customer', 'Active Customer']);
    expect(customers[0].statusId, 'cs-lead');
    expect(customers[0].notes, 'keep me');
    expect(customers[0].productIds, 'cat-gen');
    expect(customers[1].statusId, 'cs-active');
    expect(await db.select(db.interactions).get(), hasLength(1));
    expect(await db.select(db.reminders).get(), hasLength(1));

    final statuses =
        await LookupsDao(db).getByType(LookupTypes.customerStatus);
    expect(statuses.map((s) => s.code),
        ['LEAD', 'CLOSING', 'ACTIVE', 'INACTIVE', 'LOST']);
    expect(statuses.map((s) => s.labelEn),
        ['Prospect', 'Closing deal', 'Regular customer', 'Inactive', 'Lost']);
    expect(statuses.map((s) => s.labelAr).take(3),
        ['عميل محتمل', 'إغلاق الصفقة', 'عميل دائم']);
    expect(statuses.map((s) => s.sort), [1, 2, 3, 4, 5]);

    // The new tables work.
    final dao = ProductsDao(db);
    final p = await dao.insert(const ProductDraft(
        name: 'Perkins 100 kVA', categoryId: 'cat-gen', priceUsd: 18000));
    expect(p.code, 'P-0001');
    await dao.addLink(
        customerId: 'c2',
        productId: p.id,
        relation: ProductRelation.owned,
        serialNo: 'PK-123');
    expect((await dao.watchForCustomer('c2').first).single.link.serialNo,
        'PK-123');

    // Opening with the current app migrates all the way to the newest
    // schema (4 since 0.8.0).
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data.values.first, 4);
    await db.close();
  });

  test('a status the user already renamed keeps its name', () async {
    final db = AppDatabase(NativeDatabase(v2File(leadLabel: 'New enquiry')));
    final statuses =
        await LookupsDao(db).getByType(LookupTypes.customerStatus);
    expect(statuses.first.labelEn, 'New enquiry');
    expect(statuses[1].code, 'CLOSING');
    await db.close();
  });
}
