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
