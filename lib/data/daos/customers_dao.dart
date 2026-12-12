import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart';
import '../../core/ids.dart';
import '../../core/phone.dart';
import '../db/database.dart';

enum CustomerSort { name, lastContact, nextFollowUp }

/// Search + filters for the customers list.
class CustomerFilter {
  const CustomerFilter({
    this.search = '',
    this.categoryId,
    this.sourceId,
    this.city,
    this.sort = CustomerSort.name,
  });

  final String search;
  final String? categoryId;
  final String? sourceId;
  final String? city;
  final CustomerSort sort;

  int get activeFilterCount =>
      (categoryId != null ? 1 : 0) +
      (sourceId != null ? 1 : 0) +
      (city != null ? 1 : 0);

  bool get isActive => search.trim().isNotEmpty || activeFilterCount > 0;

  CustomerFilter copyWith({
    String? search,
    String? Function()? categoryId,
    String? Function()? sourceId,
    String? Function()? city,
    CustomerSort? sort,
  }) =>
      CustomerFilter(
        search: search ?? this.search,
        categoryId: categoryId != null ? categoryId() : this.categoryId,
        sourceId: sourceId != null ? sourceId() : this.sourceId,
        city: city != null ? city() : this.city,
        sort: sort ?? this.sort,
      );
}

/// One row of the customers list: the customer plus computed columns
/// (Excel Customers J, K, L) from v_customer_stats.
class CustomerListItem {
  const CustomerListItem({
    required this.customer,
    this.categoryEn,
    this.categoryAr,
    this.totalContacts = 0,
    this.lastContact,
    this.nextFollowUp,
  });

  final Customer customer;
  final String? categoryEn;
  final String? categoryAr;
  final int totalContacts;
  final String? lastContact;

  /// Earliest next follow-up among non-Closed interactions.
  final String? nextFollowUp;

  /// Status ≠ Closed AND next follow-up < [todayIso].
  bool isOverdue(String todayIso) =>
      nextFollowUp != null && nextFollowUp!.compareTo(todayIso) < 0;
}

/// Editable customer fields (Excel Customers A–I, M; code is generated).
class CustomerDraft {
  const CustomerDraft({
    required this.name,
    this.phone,
    this.phoneRaw,
    this.company,
    this.city,
    this.categoryId,
    this.sourceId,
    this.dateAdded,
    this.accountManager,
    this.notes,
  });

  final String name;
  final String? phone;
  final String? phoneRaw;
  final String? company;
  final String? city;
  final String? categoryId;
  final String? sourceId;
  final String? dateAdded;
  final String? accountManager;
  final String? notes;
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

class CustomersDao {
  CustomersDao(this.db);
  final AppDatabase db;

  static const _escape = r"ESCAPE '\'";

  Stream<List<CustomerListItem>> watchList(CustomerFilter f) {
    final where = <String>['c.deleted_at IS NULL'];
    final vars = <Variable<Object>>[];

    final term = f.search.trim();
    if (term.isNotEmpty) {
      final like = '%${escapeLike(term.toLowerCase())}%';
      final parts = <String>[
        'LOWER(c.name) LIKE ? $_escape',
        "LOWER(IFNULL(c.company, '')) LIKE ? $_escape",
        'LOWER(c.code) LIKE ? $_escape',
        "IFNULL(c.phone_raw, '') LIKE ? $_escape",
      ];
      for (var i = 0; i < 4; i++) {
        vars.add(Variable.withString(like));
      }
      final digits = phoneSearchDigits(term);
      if (digits.length >= 3) {
        parts.add("IFNULL(c.phone, '') LIKE ?");
        vars.add(Variable.withString('%$digits%'));
      }
      where.add('(${parts.join(' OR ')})');
    }
    if (f.categoryId != null) {
      where.add('c.category_id = ?');
      vars.add(Variable.withString(f.categoryId!));
    }
    if (f.sourceId != null) {
      where.add('c.source_id = ?');
      vars.add(Variable.withString(f.sourceId!));
    }
    if (f.city != null) {
      where.add('c.city = ?');
      vars.add(Variable.withString(f.city!));
    }

    final order = switch (f.sort) {
      CustomerSort.name => 'c.name COLLATE NOCASE ASC',
      CustomerSort.lastContact =>
        's.last_contact IS NULL, s.last_contact DESC, c.name COLLATE NOCASE',
      CustomerSort.nextFollowUp =>
        's.next_follow_up IS NULL, s.next_follow_up ASC, c.name COLLATE NOCASE',
    };

    final sql = '''
SELECT c.*,
  cat.label_en AS category_en,
  cat.label_ar AS category_ar,
  IFNULL(s.total_contacts, 0) AS stat_total_contacts,
  s.last_contact AS stat_last_contact,
  s.next_follow_up AS stat_next_follow_up
FROM customers c
LEFT JOIN v_customer_stats s ON s.id = c.id
LEFT JOIN lookups cat ON cat.id = c.category_id
WHERE ${where.join(' AND ')}
ORDER BY $order''';

    return db
        .customSelect(sql,
            variables: vars,
            readsFrom: {db.customers, db.interactions, db.lookups})
        .watch()
        .map((rows) => [
              for (final row in rows)
                CustomerListItem(
                  customer: db.customers.map(row.data),
                  categoryEn: row.data['category_en'] as String?,
                  categoryAr: row.data['category_ar'] as String?,
                  totalContacts: (row.data['stat_total_contacts'] as int?) ?? 0,
                  lastContact: row.data['stat_last_contact'] as String?,
                  nextFollowUp: row.data['stat_next_follow_up'] as String?,
                ),
            ]);
  }

  Future<Customer?> getById(String id) =>
      (db.select(db.customers)..where((c) => c.id.equals(id)))
          .getSingleOrNull();

  Stream<List<String>> watchCities() => db
      .customSelect(
        'SELECT DISTINCT city FROM customers WHERE deleted_at IS NULL '
        "AND city IS NOT NULL AND city <> '' ORDER BY city COLLATE NOCASE",
        readsFrom: {db.customers},
      )
      .watch()
      .map((rows) => [for (final r in rows) r.read<String>('city')]);

  /// Another active customer with the same normalised phone, if any.
  Future<Customer?> findByPhone(String phone, {String? excludeId}) {
    final q = db.select(db.customers)
      ..where((c) => c.phone.equals(phone) & c.deletedAt.isNull());
    if (excludeId != null) q.where((c) => c.id.equals(excludeId).not());
    q.limit(1);
    return q.getSingleOrNull();
  }

  /// Inserts a customer with the next code for [codes] (inside a
  /// transaction, so two saves can never get the same code).
  Future<Customer> insert(CustomerDraft d, CodeSettings codes) {
    return db.transaction(() async {
      String? categoryCode;
      if (d.categoryId != null) {
        final cat = await (db.select(db.lookups)
              ..where((l) => l.id.equals(d.categoryId!)))
            .getSingleOrNull();
        categoryCode = cat?.code;
      }
      final prefix = codes.prefixFor(categoryCode);
      final existing = await db
          .customSelect('SELECT code FROM customers WHERE code LIKE ? $_escape',
              variables: [Variable.withString('${escapeLike(prefix)}%')])
          .map((r) => r.read<String>('code'))
          .get();
      final code = formatCustomerCode(
          prefix, nextCustomerSequence(existing, prefix), codes.digits);

      final id = newId();
      await db.into(db.customers).insert(CustomersCompanion.insert(
            id: Value(id),
            code: code,
            name: d.name.trim(),
            phone: Value(_blankToNull(d.phone)),
            phoneRaw: Value(_blankToNull(d.phoneRaw)),
            company: Value(_blankToNull(d.company)),
            city: Value(_blankToNull(d.city)),
            categoryId: Value(d.categoryId),
            sourceId: Value(d.sourceId),
            dateAdded: Value(_blankToNull(d.dateAdded) ?? todayIso()),
            accountManager: Value(_blankToNull(d.accountManager)),
            notes: Value(_blankToNull(d.notes)),
          ));
      return (await getById(id))!;
    });
  }

  Future<void> update(String id, CustomerDraft d) =>
      (db.update(db.customers)..where((c) => c.id.equals(id))).write(
        CustomersCompanion(
          name: Value(d.name.trim()),
          phone: Value(_blankToNull(d.phone)),
          phoneRaw: Value(_blankToNull(d.phoneRaw)),
          company: Value(_blankToNull(d.company)),
          city: Value(_blankToNull(d.city)),
          categoryId: Value(d.categoryId),
          sourceId: Value(d.sourceId),
          dateAdded: Value(_blankToNull(d.dateAdded)),
          accountManager: Value(_blankToNull(d.accountManager)),
          notes: Value(_blankToNull(d.notes)),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> softDelete(String id) =>
      (db.update(db.customers)..where((c) => c.id.equals(id))).write(
        CustomersCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> restore(String id) =>
      (db.update(db.customers)..where((c) => c.id.equals(id))).write(
        CustomersCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );
}
