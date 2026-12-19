import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/ids.dart';
import '../db/database.dart';

abstract final class LookupTypes {
  static const contactType = 'contact_type';
  static const outcome = 'outcome';
  static const status = 'status';
  static const category = 'category';
  static const source = 'source';
  static const customerClass = 'customer_class';
  static const customerType = 'customer_type';
  static const customerStatus = 'customer_status';
  static const paymentMethod = 'payment_method';
}

class LookupsDao {
  LookupsDao(this.db);
  final AppDatabase db;

  SimpleSelectStatement<$LookupsTable, Lookup> _byType(String type,
      {bool activeOnly = true}) {
    final q = db.select(db.lookups)
      ..where((l) => l.type.equals(type) & l.deletedAt.isNull());
    if (activeOnly) q.where((l) => l.active.equals(true));
    q.orderBy([(l) => OrderingTerm.asc(l.sort)]);
    return q;
  }

  Stream<List<Lookup>> watchByType(String type, {bool activeOnly = true}) =>
      _byType(type, activeOnly: activeOnly).watch();

  Future<List<Lookup>> getByType(String type, {bool activeOnly = true}) =>
      _byType(type, activeOnly: activeOnly).get();

  /// Every lookup row (Excel export resolves names from it).
  Future<List<Lookup>> getAll() => db.select(db.lookups).get();

  Future<Lookup?> getById(String id) =>
      (db.select(db.lookups)..where((l) => l.id.equals(id))).getSingleOrNull();

  Future<Lookup?> getByCode(String type, String code) => (db.select(db.lookups)
        ..where((l) => l.type.equals(type) & l.code.equals(code)))
      .getSingleOrNull();

  /// Every row of [type], hidden ones included (Settings list editor).
  Stream<List<Lookup>> watchAllOfType(String type) =>
      _byType(type, activeOnly: false).watch();

  /// Adds an item at the end of [type]'s list. The code is generated
  /// (CUSTOM_…) so it never clashes with the seeded codes.
  Future<void> add(String type, {required String en, required String ar}) {
    return db.transaction(() async {
      final max = await db
          .customSelect(
              'SELECT IFNULL(MAX(sort), 0) AS m FROM lookups WHERE type = ?',
              variables: [Variable.withString(type)])
          .map((r) => r.read<int>('m'))
          .getSingle();
      await db.into(db.lookups).insert(LookupsCompanion.insert(
            type: type,
            code: 'CUSTOM_${newId().substring(0, 8).toUpperCase()}',
            labelEn: en.trim(),
            labelAr: ar.trim().isEmpty ? en.trim() : ar.trim(),
            sort: Value(max + 1),
          ));
    });
  }

  Future<void> rename(String id, {required String en, required String ar}) =>
      (db.update(db.lookups)..where((l) => l.id.equals(id))).write(
        LookupsCompanion(
          labelEn: Value(en.trim()),
          labelAr: Value(ar.trim().isEmpty ? en.trim() : ar.trim()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  /// Hidden items stay on old records but are not offered for new ones.
  Future<void> setActive(String id, bool active) =>
      (db.update(db.lookups)..where((l) => l.id.equals(id))).write(
        LookupsCompanion(
          active: Value(active),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  /// Saves the order of [orderedIds] (1, 2, 3 …).
  Future<void> reorder(List<String> orderedIds) => db.batch((b) {
        for (var i = 0; i < orderedIds.length; i++) {
          b.update(
            db.lookups,
            LookupsCompanion(
              sort: Value(i + 1),
              updatedAt: Value(nowUtcIso()),
            ),
            where: (l) => l.id.equals(orderedIds[i]),
          );
        }
      });
}
