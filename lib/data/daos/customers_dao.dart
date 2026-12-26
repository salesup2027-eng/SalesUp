import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart';
import '../../core/ids.dart';
import '../../core/phone.dart';
import '../db/database.dart';

enum CustomerSort {
  name,
  recentlyAdded,
  lastContact,
  nextFollowUp,
  overdueFirst,

  /// Largest amount owed first (0.8.0; sorted from the ledger, not SQL).
  balanceHighest,
}

/// Ledger filter on the customers list (0.8.0).
enum BalanceFilter { any, owing, overdue }

/// Search + filters for the customers list.
class CustomerFilter {
  const CustomerFilter({
    this.search = '',
    this.categoryIds = const {},
    this.sourceIds = const {},
    this.city,
    this.sort = CustomerSort.name,
    this.classIds = const {},
    this.typeIds = const {},
    this.statusIds = const {},
    this.productIds = const {},
    this.balance = BalanceFilter.any,
  });

  final String search;

  /// Customers who owe money / have an overdue payment (ledger).
  final BalanceFilter balance;

  /// Selected categories (empty = all).
  final Set<String> categoryIds;

  /// Selected sources (empty = all).
  final Set<String> sourceIds;
  final String? city;
  final CustomerSort sort;

  /// Class A/B/C, type, status and product interest (empty = all).
  final Set<String> classIds;
  final Set<String> typeIds;
  final Set<String> statusIds;
  final Set<String> productIds;

  /// Filters set in the filter sheet (the status / class chips on the list
  /// are counted separately).
  int get activeFilterCount =>
      categoryIds.length +
      sourceIds.length +
      typeIds.length +
      productIds.length +
      (city != null ? 1 : 0);

  int get chipFilterCount =>
      statusIds.length +
      classIds.length +
      (balance == BalanceFilter.any ? 0 : 1);

  bool get isActive =>
      search.trim().isNotEmpty || activeFilterCount > 0 || chipFilterCount > 0;

  CustomerFilter copyWith({
    String? search,
    Set<String>? categoryIds,
    Set<String>? sourceIds,
    String? Function()? city,
    CustomerSort? sort,
    Set<String>? classIds,
    Set<String>? typeIds,
    Set<String>? statusIds,
    Set<String>? productIds,
    BalanceFilter? balance,
  }) =>
      CustomerFilter(
        search: search ?? this.search,
        categoryIds: categoryIds ?? this.categoryIds,
        sourceIds: sourceIds ?? this.sourceIds,
        city: city != null ? city() : this.city,
        sort: sort ?? this.sort,
        classIds: classIds ?? this.classIds,
        typeIds: typeIds ?? this.typeIds,
        statusIds: statusIds ?? this.statusIds,
        productIds: productIds ?? this.productIds,
        balance: balance ?? this.balance,
      );
}

/// Home dashboard counts (all computed in SQL). Follow-up counts are per
/// open interaction (Excel Follow-Up Log rows), not per customer.
class DashboardCounts {
  const DashboardCounts({
    this.totalCustomers = 0,
    this.newInPeriod = 0,
    this.overdue = 0,
    this.dueToday = 0,
    this.thisWeek = 0,
    this.dueInPeriod = 0,
  });

  final int totalCustomers;
  final int newInPeriod;
  final int overdue;
  final int dueToday;

  /// Due from today to the end of the week.
  final int thisWeek;

  /// Next follow-ups that fall inside the selected period.
  final int dueInPeriod;
}

/// Customers per status and per class (chips on the Customers screen).
/// A null key counts customers with no value set.
class ClassificationCounts {
  const ClassificationCounts({
    this.total = 0,
    this.byStatus = const {},
    this.byClass = const {},
  });

  final int total;
  final Map<String?, int> byStatus;
  final Map<String?, int> byClass;
}

/// A label with a count (Reports bars).
class NamedCount {
  const NamedCount({required this.labelEn, required this.labelAr, required this.count});
  final String labelEn;
  final String labelAr;
  final int count;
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
    this.nameAlt,
    this.contactPerson,
    this.jobTitle,
    this.phone2,
    this.phone2Raw,
    this.whatsapp,
    this.whatsappRaw,
    this.email,
    this.state,
    this.address,
    this.commercialRegNo,
    this.taxNo,
    this.classId,
    this.typeId,
    this.statusId,
    this.productIds = const [],
    this.creditLimit,
    this.creditCurrency,
    this.paymentTerms,
  });

  final String name;
  final String? nameAlt;
  final String? contactPerson;
  final String? jobTitle;
  final String? phone2;
  final String? phone2Raw;
  final String? whatsapp;
  final String? whatsappRaw;
  final String? email;
  final String? state;
  final String? address;
  final String? commercialRegNo;
  final String? taxNo;
  final String? classId;
  final String? typeId;
  final String? statusId;

  /// Product interest (category lookup ids). The first one is the
  /// customer's main category.
  final List<String> productIds;
  final double? creditLimit;
  final String? creditCurrency;
  final String? paymentTerms;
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

/// A customer to add from an Excel file, with its code in the file if any.
class CustomerImportItem {
  const CustomerImportItem(this.draft, {this.code});
  final CustomerDraft draft;
  final String? code;
}

/// A list value (category, source …) the file has and the app does not.
class NewLookup {
  const NewLookup({required this.id, required this.type, required this.label});
  final String id;
  final String type;
  final String label;
}

/// What an import changed (needed to undo it).
class CustomerImportOutcome {
  const CustomerImportOutcome({
    required this.createdIds,
    required this.before,
    required this.createdLookupIds,
  });

  final List<String> createdIds;

  /// Customers whose empty fields were filled, as they were before.
  final List<Customer> before;
  final List<String> createdLookupIds;
}

class CustomersDao {
  CustomersDao(this.db);
  final AppDatabase db;

  static const _escape = r"ESCAPE '\'";

  static const _selectList = '''
SELECT c.*,
  cat.label_en AS category_en,
  cat.label_ar AS category_ar,
  IFNULL(s.total_contacts, 0) AS stat_total_contacts,
  s.last_contact AS stat_last_contact,
  s.next_follow_up AS stat_next_follow_up
FROM customers c
LEFT JOIN v_customer_stats s ON s.id = c.id
LEFT JOIN lookups cat ON cat.id = c.category_id''';

  Stream<List<CustomerListItem>> _watchItems(
          String sql, List<Variable<Object>> vars) =>
      db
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
                    totalContacts:
                        (row.data['stat_total_contacts'] as int?) ?? 0,
                    lastContact: row.data['stat_last_contact'] as String?,
                    nextFollowUp: row.data['stat_next_follow_up'] as String?,
                  ),
              ]);

  static String _placeholders(int n) => List.filled(n, '?').join(', ');

  /// Customers list. [today] (`YYYY-MM-DD`) is used by the Overdue-first sort.
  Stream<List<CustomerListItem>> watchList(CustomerFilter f, {String? today}) {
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
        "LOWER(IFNULL(c.name_alt, '')) LIKE ? $_escape",
        "LOWER(IFNULL(c.contact_person, '')) LIKE ? $_escape",
        "LOWER(IFNULL(c.email, '')) LIKE ? $_escape",
      ];
      for (var i = 0; i < 7; i++) {
        vars.add(Variable.withString(like));
      }
      final digits = phoneSearchDigits(term);
      if (digits.length >= 3) {
        parts.add("(IFNULL(c.phone, '') || ' ' || IFNULL(c.phone2, '') || "
            "' ' || IFNULL(c.whatsapp, '')) LIKE ?");
        vars.add(Variable.withString('%$digits%'));
      }
      where.add('(${parts.join(' OR ')})');
    }
    if (f.categoryIds.isNotEmpty) {
      where.add('c.category_id IN (${_placeholders(f.categoryIds.length)})');
      vars.addAll(f.categoryIds.map(Variable.withString));
    }
    if (f.sourceIds.isNotEmpty) {
      where.add('c.source_id IN (${_placeholders(f.sourceIds.length)})');
      vars.addAll(f.sourceIds.map(Variable.withString));
    }
    if (f.city != null) {
      where.add('c.city = ?');
      vars.add(Variable.withString(f.city!));
    }
    void inSet(String column, Set<String> ids) {
      if (ids.isEmpty) return;
      where.add('c.$column IN (${_placeholders(ids.length)})');
      vars.addAll(ids.map(Variable.withString));
    }

    inSet('class_id', f.classIds);
    inSet('type_id', f.typeIds);
    inSet('status_id', f.statusIds);
    if (f.productIds.isNotEmpty) {
      // Any of the selected products (ids are UUIDs, so LIKE is exact).
      where.add('(${List.filled(f.productIds.length, "IFNULL(c.product_ids, '') LIKE ?").join(' OR ')})');
      vars.addAll(f.productIds.map((id) => Variable.withString('%$id%')));
    }

    final order = switch (f.sort) {
      CustomerSort.name ||
      CustomerSort.balanceHighest =>
        'c.name COLLATE NOCASE ASC',
      CustomerSort.recentlyAdded =>
        'c.created_at DESC, c.name COLLATE NOCASE',
      CustomerSort.lastContact =>
        's.last_contact IS NULL, s.last_contact DESC, c.name COLLATE NOCASE',
      CustomerSort.nextFollowUp =>
        's.next_follow_up IS NULL, s.next_follow_up ASC, c.name COLLATE NOCASE',
      CustomerSort.overdueFirst =>
        'CASE WHEN s.next_follow_up < ? THEN 0 ELSE 1 END, '
            's.next_follow_up IS NULL, s.next_follow_up ASC, '
            'c.name COLLATE NOCASE',
    };
    if (f.sort == CustomerSort.overdueFirst) {
      vars.add(Variable.withString(today ?? todayIso()));
    }

    return _watchItems(
        '$_selectList\nWHERE ${where.join(' AND ')}\nORDER BY $order', vars);
  }

  /// Customers whose next follow-up is within [from]..[to] (inclusive,
  /// `YYYY-MM-DD`, null = open), earliest first.
  Stream<List<CustomerListItem>> watchByFollowUp(
      {String? from, String? to, int? limit}) {
    final where = <String>[
      'c.deleted_at IS NULL',
      's.next_follow_up IS NOT NULL',
    ];
    final vars = <Variable<Object>>[];
    if (from != null) {
      where.add('s.next_follow_up >= ?');
      vars.add(Variable.withString(from));
    }
    if (to != null) {
      where.add('s.next_follow_up <= ?');
      vars.add(Variable.withString(to));
    }
    final lim = limit != null ? '\nLIMIT $limit' : '';
    return _watchItems(
        '$_selectList\nWHERE ${where.join(' AND ')}\n'
        'ORDER BY s.next_follow_up ASC, c.name COLLATE NOCASE$lim',
        vars);
  }

  /// Home counts. Dates are `YYYY-MM-DD`. Follow-up counts are per open
  /// (not Closed) interaction, like the Excel log and reports.
  Stream<DashboardCounts> watchDashboard({
    required String today,
    required String weekEnd,
    required String periodFrom,
    required String periodTo,
  }) {
    const sql = '''
SELECT
  (SELECT COUNT(*) FROM customers WHERE deleted_at IS NULL) AS total,
  (SELECT COUNT(*) FROM customers WHERE deleted_at IS NULL
     AND date_added >= ? AND date_added <= ?) AS new_in_period,
  COUNT(CASE WHEN q.nfu < ? THEN 1 END) AS overdue,
  COUNT(CASE WHEN q.nfu = ? THEN 1 END) AS due_today,
  COUNT(CASE WHEN q.nfu >= ? AND q.nfu <= ? THEN 1 END) AS this_week,
  COUNT(CASE WHEN q.nfu >= ? AND q.nfu <= ? THEN 1 END) AS due_in_period
FROM (
  SELECT i.next_follow_up AS nfu
  FROM interactions i
  JOIN customers c ON c.id = i.customer_id AND c.deleted_at IS NULL
  LEFT JOIN lookups st ON st.id = i.status_id
  WHERE i.deleted_at IS NULL
    AND IFNULL(st.code, '') <> 'CLOSED'
    AND i.next_follow_up IS NOT NULL AND i.next_follow_up <> ''
) q''';
    return db
        .customSelect(sql, variables: [
          Variable.withString(periodFrom),
          Variable.withString(periodTo),
          Variable.withString(today),
          Variable.withString(today),
          Variable.withString(today),
          Variable.withString(weekEnd),
          Variable.withString(periodFrom),
          Variable.withString(periodTo),
        ], readsFrom: {
          db.customers,
          db.interactions,
          db.lookups
        })
        .watchSingle()
        .map((r) => DashboardCounts(
              totalCustomers: r.read<int>('total'),
              newInPeriod: r.read<int>('new_in_period'),
              overdue: r.read<int>('overdue'),
              dueToday: r.read<int>('due_today'),
              thisWeek: r.read<int>('this_week'),
              dueInPeriod: r.read<int>('due_in_period'),
            ));
  }

  /// Active customers per category or source lookup, largest first.
  Stream<List<NamedCount>> watchCountsByLookup(String column) {
    assert(column == 'category_id' || column == 'source_id');
    final sql = '''
SELECT l.label_en AS label_en, l.label_ar AS label_ar, COUNT(*) AS n
FROM customers c
JOIN lookups l ON l.id = c.$column
WHERE c.deleted_at IS NULL
GROUP BY l.id
ORDER BY n DESC, l.sort''';
    return db
        .customSelect(sql, readsFrom: {db.customers, db.lookups})
        .watch()
        .map((rows) => [
              for (final r in rows)
                NamedCount(
                  labelEn: r.read<String>('label_en'),
                  labelAr: r.read<String>('label_ar'),
                  count: r.read<int>('n'),
                ),
            ]);
  }

  /// Top [limit] cities by active customers.
  Stream<List<NamedCount>> watchTopCities({int limit = 5}) => db
      .customSelect(
        'SELECT city, COUNT(*) AS n FROM customers WHERE deleted_at IS NULL '
        "AND city IS NOT NULL AND city <> '' GROUP BY city "
        'ORDER BY n DESC, city COLLATE NOCASE LIMIT $limit',
        readsFrom: {db.customers},
      )
      .watch()
      .map((rows) => [
            for (final r in rows)
              NamedCount(
                labelEn: r.read<String>('city'),
                labelAr: r.read<String>('city'),
                count: r.read<int>('n'),
              ),
          ]);

  /// Active customers per status and per class.
  Stream<ClassificationCounts> watchClassificationCounts() => db
      .customSelect(
        'SELECT status_id, class_id, COUNT(*) AS n FROM customers '
        'WHERE deleted_at IS NULL GROUP BY status_id, class_id',
        readsFrom: {db.customers},
      )
      .watch()
      .map((rows) {
        var total = 0;
        final byStatus = <String?, int>{};
        final byClass = <String?, int>{};
        for (final r in rows) {
          final n = r.read<int>('n');
          total += n;
          byStatus.update(r.readNullable<String>('status_id'), (v) => v + n,
              ifAbsent: () => n);
          byClass.update(r.readNullable<String>('class_id'), (v) => v + n,
              ifAbsent: () => n);
        }
        return ClassificationCounts(
            total: total, byStatus: byStatus, byClass: byClass);
      });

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

  /// Another active customer with the same normalised phone (in its
  /// phone, second phone or WhatsApp number), if any.
  Future<Customer?> findByPhone(String phone, {String? excludeId}) =>
      findByAnyPhone([phone], excludeId: excludeId);

  Future<Customer?> findByAnyPhone(Iterable<String> phones,
      {String? excludeId}) {
    final list = phones.toSet().toList();
    if (list.isEmpty) return Future.value(null);
    final q = db.select(db.customers)
      ..where((c) =>
          (c.phone.isIn(list) | c.phone2.isIn(list) | c.whatsapp.isIn(list)) &
          c.deletedAt.isNull());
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
      await db.into(db.customers).insert(_newRow(id, code, d));
      return (await getById(id))!;
    });
  }

  /// Excel import: adds [newCustomers] and [newLookups] and fills the empty
  /// fields of the customers in [fill], all or nothing. A code from the file
  /// is kept when it is free; the others get the next code for [codes].
  Future<CustomerImportOutcome> importAll({
    required List<CustomerImportItem> newCustomers,
    required List<NewLookup> newLookups,
    required List<(String, CustomerDraft)> fill,
    required CodeSettings codes,
  }) {
    return db.transaction(() async {
      final lookups = await db.select(db.lookups).get();
      final categoryCodes = {for (final l in lookups) l.id: l.code};
      final sorts = <String, int>{};
      for (final l in lookups) {
        if (l.sort > (sorts[l.type] ?? 0)) sorts[l.type] = l.sort;
      }
      final lookupRows = <LookupsCompanion>[];
      for (final n in newLookups) {
        final sort = (sorts[n.type] ?? 0) + 1;
        sorts[n.type] = sort;
        lookupRows.add(LookupsCompanion.insert(
          id: Value(n.id),
          type: n.type,
          code: 'CUSTOM_${n.id.substring(0, 8).toUpperCase()}',
          labelEn: n.label,
          labelAr: n.label,
          sort: Value(sort),
        ));
      }

      // Deleted customers keep their code, so their codes count as used.
      final used = (await db
              .customSelect('SELECT code FROM customers')
              .map((r) => r.read<String>('code'))
              .get())
          .toSet();
      final kept = <int, String>{};
      for (var i = 0; i < newCustomers.length; i++) {
        final code = newCustomers[i].code;
        if (code != null && used.add(code)) kept[i] = code;
      }
      final next = <String, int>{};
      final ids = <String>[];
      final rows = <CustomersCompanion>[];
      for (var i = 0; i < newCustomers.length; i++) {
        final d = newCustomers[i].draft;
        var code = kept[i];
        if (code == null) {
          final prefix = codes.prefixFor(categoryCodes[d.categoryId]);
          final seq = next[prefix] ?? nextCustomerSequence(used, prefix);
          next[prefix] = seq + 1;
          code = formatCustomerCode(prefix, seq, codes.digits);
        }
        final id = newId();
        ids.add(id);
        rows.add(_newRow(id, code, d));
      }
      await db.batch((b) {
        b.insertAll(db.lookups, lookupRows);
        b.insertAll(db.customers, rows);
      });

      final before = <String, Customer>{};
      for (final (id, d) in fill) {
        final c = await getById(id);
        if (c == null) continue;
        final filled = _fillBlanks(c, d);
        if (filled == c) continue;
        before.putIfAbsent(id, () => c);
        await db.update(db.customers).replace(filled.copyWith(
            updatedAt: nowUtcIso(), deviceId: DeviceIdHolder.value));
      }
      return CustomerImportOutcome(
        createdIds: ids,
        before: before.values.toList(),
        createdLookupIds: [for (final n in newLookups) n.id],
      );
    });
  }

  /// Takes back an import that was just made: removes what it added and puts
  /// the filled customers back as they were.
  Future<void> undoImport(CustomerImportOutcome o) => db.transaction(() async {
        for (final c in o.before) {
          await db.update(db.customers).replace(c);
        }
        await db.batch((b) {
          for (final id in o.createdIds) {
            b.deleteWhere(db.customers, (c) => c.id.equals(id));
          }
          for (final id in o.createdLookupIds) {
            b.deleteWhere(db.lookups, (l) => l.id.equals(id));
          }
        });
      });

  Future<void> update(String id, CustomerDraft d) {
    final x = _extra(d);
    return (db.update(db.customers)..where((c) => c.id.equals(id))).write(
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
          nameAlt: x.nameAlt,
          contactPerson: x.contactPerson,
          jobTitle: x.jobTitle,
          phone2: x.phone2,
          phone2Raw: x.phone2Raw,
          whatsapp: x.whatsapp,
          whatsappRaw: x.whatsappRaw,
          email: x.email,
          state: x.state,
          address: x.address,
          commercialRegNo: x.commercialRegNo,
          taxNo: x.taxNo,
          classId: x.classId,
          typeId: x.typeId,
          statusId: x.statusId,
          productIds: x.productIds,
          creditLimit: x.creditLimit,
          creditCurrency: x.creditCurrency,
          paymentTerms: x.paymentTerms,
        ),
      );
  }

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

/// A full insert row for a new customer.
CustomersCompanion _newRow(String id, String code, CustomerDraft d) =>
    _extra(d).copyWith(
      id: Value(id),
      code: Value(code),
      name: Value(d.name.trim()),
      phone: Value(_blankToNull(d.phone)),
      phoneRaw: Value(_blankToNull(d.phoneRaw)),
      company: Value(_blankToNull(d.company)),
      city: Value(_blankToNull(d.city)),
      categoryId: Value(d.categoryId),
      sourceId: Value(d.sourceId),
      dateAdded: Value(_blankToNull(d.dateAdded) ?? todayIso()),
      accountManager: Value(_blankToNull(d.accountManager)),
      notes: Value(_blankToNull(d.notes)),
    );

/// [c] with its empty fields taken from [d]; nothing is overwritten.
Customer _fillBlanks(Customer c, CustomerDraft d) {
  Value<String?> pick(String? old, String? fresh) =>
      Value(_blankToNull(old) == null ? _blankToNull(fresh) ?? old : old);
  final known = {?c.phone, ?c.phone2, ?c.whatsapp};
  // A number the customer already has is not repeated in another field.
  bool addNumber(String? old, String? oldRaw, String? fresh) =>
      _blankToNull(old) == null &&
      _blankToNull(oldRaw) == null &&
      fresh != null &&
      known.add(fresh);
  final phone = addNumber(c.phone, c.phoneRaw, d.phone);
  final phone2 = addNumber(c.phone2, c.phone2Raw, d.phone2);
  final whatsapp = addNumber(c.whatsapp, c.whatsappRaw, d.whatsapp);
  final noProducts = c.categoryId == null && splitIds(c.productIds).isEmpty;
  final noCredit = c.creditLimit == null && d.creditLimit != null;
  return c.copyWith(
    phone: Value(phone ? d.phone : c.phone),
    phoneRaw: Value(phone ? d.phoneRaw : c.phoneRaw),
    phone2: Value(phone2 ? d.phone2 : c.phone2),
    phone2Raw: Value(phone2 ? d.phone2Raw : c.phone2Raw),
    whatsapp: Value(whatsapp ? d.whatsapp : c.whatsapp),
    whatsappRaw: Value(whatsapp ? d.whatsappRaw : c.whatsappRaw),
    company: pick(c.company, d.company),
    city: pick(c.city, d.city),
    accountManager: pick(c.accountManager, d.accountManager),
    notes: pick(c.notes, d.notes),
    nameAlt: pick(c.nameAlt, d.nameAlt),
    contactPerson: pick(c.contactPerson, d.contactPerson),
    jobTitle: pick(c.jobTitle, d.jobTitle),
    email: pick(c.email, d.email),
    state: pick(c.state, d.state),
    address: pick(c.address, d.address),
    commercialRegNo: pick(c.commercialRegNo, d.commercialRegNo),
    taxNo: pick(c.taxNo, d.taxNo),
    paymentTerms: pick(c.paymentTerms, d.paymentTerms),
    sourceId: pick(c.sourceId, d.sourceId),
    classId: pick(c.classId, d.classId),
    typeId: pick(c.typeId, d.typeId),
    statusId: pick(c.statusId, d.statusId),
    categoryId: Value(noProducts ? d.categoryId : c.categoryId),
    productIds: Value(noProducts && d.productIds.isNotEmpty
        ? d.productIds.join(',')
        : c.productIds),
    creditLimit: Value(noCredit ? d.creditLimit : c.creditLimit),
    creditCurrency: Value(noCredit ? d.creditCurrency : c.creditCurrency),
  );
}

/// Registration and classification columns of [d] (schema 2).
CustomersCompanion _extra(CustomerDraft d) {
  final products = d.productIds.where((p) => p.isNotEmpty).toList();
  return CustomersCompanion(
    nameAlt: Value(_blankToNull(d.nameAlt)),
    contactPerson: Value(_blankToNull(d.contactPerson)),
    jobTitle: Value(_blankToNull(d.jobTitle)),
    phone2: Value(_blankToNull(d.phone2)),
    phone2Raw: Value(_blankToNull(d.phone2Raw)),
    whatsapp: Value(_blankToNull(d.whatsapp)),
    whatsappRaw: Value(_blankToNull(d.whatsappRaw)),
    email: Value(_blankToNull(d.email)),
    state: Value(_blankToNull(d.state)),
    address: Value(_blankToNull(d.address)),
    commercialRegNo: Value(_blankToNull(d.commercialRegNo)),
    taxNo: Value(_blankToNull(d.taxNo)),
    classId: Value(d.classId),
    typeId: Value(d.typeId),
    statusId: Value(d.statusId),
    productIds: Value(products.isEmpty ? null : products.join(',')),
    creditLimit: Value(d.creditLimit),
    creditCurrency: Value(d.creditLimit == null ? null : d.creditCurrency),
    paymentTerms: Value(_blankToNull(d.paymentTerms)),
  );
}

/// `id1,id2` → [id1, id2].
List<String> splitIds(String? csv) => (csv ?? '')
    .split(',')
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();
