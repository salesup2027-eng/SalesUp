import 'package:drift/drift.dart';

import '../db/database.dart';

abstract final class LookupTypes {
  static const contactType = 'contact_type';
  static const outcome = 'outcome';
  static const status = 'status';
  static const category = 'category';
  static const source = 'source';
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

  Future<Lookup?> getById(String id) =>
      (db.select(db.lookups)..where((l) => l.id.equals(id))).getSingleOrNull();

  Future<Lookup?> getByCode(String type, String code) => (db.select(db.lookups)
        ..where((l) => l.type.equals(type) & l.code.equals(code)))
      .getSingleOrNull();
}
