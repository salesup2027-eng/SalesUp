import 'package:drift/drift.dart';

import 'database.dart';
import 'seed.dart';

/// Schema 1 → 2 (0.5.0): customer registration data and classification,
/// the reminders table, and the new lists. Only adds; no row is changed
/// except that a customer's category becomes its first product interest.
Future<void> migrateToV2(AppDatabase db, Migrator m) async {
  final c = db.customers;
  for (final column in <GeneratedColumn>[
    c.nameAlt,
    c.contactPerson,
    c.jobTitle,
    c.phone2,
    c.phone2Raw,
    c.whatsapp,
    c.whatsappRaw,
    c.email,
    c.state,
    c.address,
    c.commercialRegNo,
    c.taxNo,
    c.classId,
    c.typeId,
    c.statusId,
    c.productIds,
    c.creditLimit,
    c.creditCurrency,
    c.paymentTerms,
  ]) {
    await m.addColumn(c, column);
  }

  await m.createTable(db.reminders);
  await m.createIndex(db.idxRemindersDue);
  await m.createIndex(db.idxRemindersCustomer);

  await db.batch((b) {
    b.insertAll(db.lookups, lookupCompanions(lookupSeedV2),
        mode: InsertMode.insertOrIgnore);
  });

  await db.customStatement(
      'UPDATE customers SET product_ids = category_id '
      'WHERE category_id IS NOT NULL AND product_ids IS NULL');
}

/// Schema 2 → 3 (0.6.0): product catalog and customer products, and the
/// customer status list becomes Prospect / Closing deal / Regular customer /
/// Inactive / Lost. Only adds; existing customers keep their status:
/// Lead → Prospect and Active → Regular customer (same rows, new labels).
Future<void> migrateToV3(AppDatabase db, Migrator m) async {
  await m.createTable(db.products);
  await m.createIndex(db.idxProductsName);
  await m.createIndex(db.idxProductsCategory);
  await m.createTable(db.customerProducts);
  await m.createIndex(db.idxCustomerProductsCustomer);
  await m.createIndex(db.idxCustomerProductsProduct);
  await applyCustomerStatusV3(db);
}

/// Renames Lead / Active (only if the user has not renamed them already)
/// and inserts "Closing deal" right after Prospect. Safe to run twice.
Future<void> applyCustomerStatusV3(AppDatabase db) async {
  const type = 'customer_status';
  await db.customStatement(
      "UPDATE lookups SET label_en = 'Prospect' "
      "WHERE type = '$type' AND code = 'LEAD' AND label_en = 'Lead'");
  await db.customStatement(
      "UPDATE lookups SET label_en = 'Regular customer', label_ar = 'عميل دائم' "
      "WHERE type = '$type' AND code = 'ACTIVE' AND label_en = 'Active'");

  final exists = await db
      .customSelect(
          "SELECT COUNT(*) AS n FROM lookups WHERE type = '$type' "
          "AND code = 'CLOSING'")
      .map((r) => r.read<int>('n'))
      .getSingle();
  if (exists > 0) return;

  final leadSort = await db
      .customSelect(
          "SELECT sort FROM lookups WHERE type = '$type' AND code = 'LEAD'")
      .map((r) => r.read<int>('sort'))
      .getSingleOrNull();
  final at = (leadSort ?? 0) + 1;
  await db.customStatement(
      "UPDATE lookups SET sort = sort + 1 WHERE type = '$type' AND sort >= ?",
      [at]);
  await db.into(db.lookups).insert(LookupsCompanion.insert(
        type: type,
        code: 'CLOSING',
        labelEn: 'Closing deal',
        labelAr: 'إغلاق الصفقة',
        sort: Value(at),
        isSystem: const Value(true),
      ));
}

/// Schema 3 → 4 (0.8.0): customer ledger, exchange rates and the payment
/// method list. Only adds; no existing row is changed.
Future<void> migrateToV4(AppDatabase db, Migrator m) async {
  await m.createTable(db.ledgerEntries);
  await m.createIndex(db.idxLedgerCustomerDate);
  await m.createIndex(db.idxLedgerDate);
  await m.createTable(db.exchangeRates);
  await db.batch((b) {
    b.insertAll(db.lookups, lookupCompanions(paymentMethodSeed),
        mode: InsertMode.insertOrIgnore);
  });
}
