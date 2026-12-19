import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart';
import '../../core/ids.dart';
import '../../core/ledger.dart';
import '../db/database.dart';

/// Ledger numbers: L-0001 …
const ledgerCodePrefix = 'L-';
const ledgerCodeDigits = 4;

/// Fields typed on the ledger entry form.
class LedgerDraft {
  const LedgerDraft({
    required this.customerId,
    required this.kind,
    required this.entryDate,
    required this.amount,
    required this.currency,
    this.dueDate,
    this.reference,
    this.methodId,
    this.chequeNo,
    this.chequeDueDate,
    this.productId,
    this.interactionId,
    this.notes,
  });

  final String customerId;
  final LedgerKind kind;
  final String entryDate;
  final double amount;
  final String currency;
  final String? dueDate;
  final String? reference;
  final String? methodId;
  final String? chequeNo;
  final String? chequeDueDate;
  final String? productId;
  final String? interactionId;
  final String? notes;
}

/// A ledger row with the names shown next to it.
class LedgerListItem {
  const LedgerListItem({
    required this.entry,
    this.methodEn,
    this.methodAr,
    this.productName,
    this.customerName,
    this.customerCode,
  });

  final LedgerEntry entry;
  final String? methodEn;
  final String? methodAr;
  final String? productName;
  final String? customerName;
  final String? customerCode;

  LedgerKind get kind => LedgerKind.fromCode(entry.kind);
}

/// One customer's balances (Excel Balances sheet, customers list).
class CustomerBalanceRow {
  const CustomerBalanceRow({
    required this.customerId,
    required this.customerCode,
    required this.customerName,
    required this.balances,
  });

  final String customerId;
  final String customerCode;
  final String customerName;
  final List<CurrencyBalance> balances;
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

LedgerLine lineOf(LedgerEntry e) => LedgerLine(
      kind: LedgerKind.fromCode(e.kind),
      amount: e.amount,
      currency: e.currency,
      entryDate: e.entryDate,
      dueDate: e.dueDate,
    );

class LedgerDao {
  LedgerDao(this.db);
  final AppDatabase db;

  static const _escape = r"ESCAPE '\'";

  static const _selectItems = '''
SELECT e.*,
  m.label_en AS method_en, m.label_ar AS method_ar,
  p.name AS product_name,
  c.name AS customer_name, c.code AS customer_code
FROM ledger_entries e
JOIN customers c ON c.id = e.customer_id
LEFT JOIN lookups m ON m.id = e.method_id
LEFT JOIN products p ON p.id = e.product_id''';

  List<LedgerListItem> _items(List<QueryRow> rows) => [
        for (final r in rows)
          LedgerListItem(
            entry: db.ledgerEntries.map(r.data),
            methodEn: r.data['method_en'] as String?,
            methodAr: r.data['method_ar'] as String?,
            productName: r.data['product_name'] as String?,
            customerName: r.data['customer_name'] as String?,
            customerCode: r.data['customer_code'] as String?,
          ),
      ];

  Set<ResultSetImplementation> get _reads =>
      {db.ledgerEntries, db.customers, db.lookups, db.products};

  /// One customer's entries, newest first (or oldest first).
  Stream<List<LedgerListItem>> watchForCustomer(String customerId,
      {bool newestFirst = true}) {
    final dir = newestFirst ? 'DESC' : 'ASC';
    return db
        .customSelect(
          '$_selectItems\nWHERE e.deleted_at IS NULL AND e.customer_id = ?\n'
          'ORDER BY e.entry_date $dir, e.created_at $dir',
          variables: [Variable.withString(customerId)],
          readsFrom: _reads,
        )
        .watch()
        .map(_items);
  }

  /// Every entry of active customers between [from] and [to] (inclusive,
  /// null = open), for the Excel workbook. Optional single customer.
  Future<List<LedgerListItem>> allForExport(
      {String? from, String? to, String? customerId}) {
    final where = ['e.deleted_at IS NULL', 'c.deleted_at IS NULL'];
    final vars = <Variable<Object>>[];
    if (from != null) {
      where.add('e.entry_date >= ?');
      vars.add(Variable.withString(from));
    }
    if (to != null) {
      where.add('e.entry_date <= ?');
      vars.add(Variable.withString(to));
    }
    if (customerId != null) {
      where.add('e.customer_id = ?');
      vars.add(Variable.withString(customerId));
    }
    return db
        .customSelect(
          '$_selectItems\nWHERE ${where.join(' AND ')}\n'
          'ORDER BY e.entry_date, e.created_at',
          variables: vars,
          readsFrom: _reads,
        )
        .get()
        .then(_items);
  }

  Future<LedgerEntry?> getById(String id) =>
      (db.select(db.ledgerEntries)..where((e) => e.id.equals(id)))
          .getSingleOrNull();

  /// One customer's balances per currency.
  Stream<List<CurrencyBalance>> watchCustomerBalances(String customerId,
      {required String today}) {
    final q = db.select(db.ledgerEntries)
      ..where((e) => e.customerId.equals(customerId) & e.deletedAt.isNull());
    return q
        .watch()
        .map((rows) => computeBalances(rows.map(lineOf), today: today));
  }

  Future<List<CustomerBalanceRow>> _balanceRows(
      List<LedgerEntry> entries, List<Customer> customers, String today) async {
    final byCustomer = <String, List<LedgerEntry>>{};
    for (final e in entries) {
      byCustomer.putIfAbsent(e.customerId, () => []).add(e);
    }
    return [
      for (final c in customers)
        if (byCustomer[c.id] case final list?)
          CustomerBalanceRow(
            customerId: c.id,
            customerCode: c.code,
            customerName: c.name,
            balances: computeBalances(list.map(lineOf), today: today),
          ),
    ];
  }

  Future<List<LedgerEntry>> _activeEntries() {
    final q = db.select(db.ledgerEntries).join([
      innerJoin(db.customers, db.customers.id.equalsExp(db.ledgerEntries.customerId)),
    ])
      ..where(db.ledgerEntries.deletedAt.isNull() & db.customers.deletedAt.isNull());
    return q.map((r) => r.readTable(db.ledgerEntries)).get();
  }

  /// Balances of every active customer that has ledger entries, by code.
  Future<List<CustomerBalanceRow>> allBalances(
      {required String today, String? customerId}) async {
    final entries = (await _activeEntries())
        .where((e) => customerId == null || e.customerId == customerId)
        .toList();
    final ids = entries.map((e) => e.customerId).toSet();
    final customers = await (db.select(db.customers)
          ..where((c) => c.id.isIn(ids))
          ..orderBy([(c) => OrderingTerm.asc(c.code)]))
        .get();
    return _balanceRows(entries, customers, today);
  }

  /// Totals for Home: owed and overdue per currency.
  Stream<ReceivableTotals> watchReceivables({required String today}) {
    final q = db.select(db.ledgerEntries).join([
      innerJoin(db.customers, db.customers.id.equalsExp(db.ledgerEntries.customerId)),
    ])
      ..where(db.ledgerEntries.deletedAt.isNull() & db.customers.deletedAt.isNull());
    return q.watch().map((rows) {
      final byCustomer = <String, List<LedgerLine>>{};
      for (final r in rows) {
        final e = r.readTable(db.ledgerEntries);
        byCustomer.putIfAbsent(e.customerId, () => []).add(lineOf(e));
      }
      return sumReceivables(byCustomer.values
          .map((lines) => computeBalances(lines, today: today)));
    });
  }

  /// Balances of every customer with ledger entries, by customer id.
  Stream<Map<String, List<CurrencyBalance>>> watchBalancesByCustomer(
      {required String today}) {
    final q = db.select(db.ledgerEntries)..where((e) => e.deletedAt.isNull());
    return q.watch().map((rows) {
      final byCustomer = <String, List<LedgerLine>>{};
      for (final e in rows) {
        byCustomer.putIfAbsent(e.customerId, () => []).add(lineOf(e));
      }
      return byCustomer
          .map((id, lines) => MapEntry(id, computeBalances(lines, today: today)));
    });
  }

  LedgerEntriesCompanion _companion(LedgerDraft d) {
    final isCheque = d.chequeNo != null || d.chequeDueDate != null;
    return LedgerEntriesCompanion(
      customerId: Value(d.customerId),
      kind: Value(d.kind.code),
      entryDate: Value(d.entryDate),
      dueDate: Value(d.kind.debit ? _blankToNull(d.dueDate) : null),
      reference: Value(_blankToNull(d.reference)),
      amount: Value(d.amount.abs()),
      currency: Value(d.currency),
      methodId: Value(d.kind.debit ? null : d.methodId),
      chequeNo: Value(isCheque ? _blankToNull(d.chequeNo) : null),
      chequeDueDate: Value(isCheque ? _blankToNull(d.chequeDueDate) : null),
      productId: Value(d.productId),
      interactionId: Value(d.interactionId),
      notes: Value(_blankToNull(d.notes)),
    );
  }

  /// Inserts with the next L-number (inside a transaction, so two saves
  /// never get the same number).
  Future<LedgerEntry> insert(LedgerDraft d) {
    if (!(d.amount > 0)) {
      throw ArgumentError.value(d.amount, 'amount', 'must be more than 0');
    }
    return db.transaction(() async {
      final existing = await db
          .customSelect(
              'SELECT code FROM ledger_entries WHERE code LIKE ? $_escape',
              variables: [
                Variable.withString('${escapeLike(ledgerCodePrefix)}%')
              ])
          .map((r) => r.read<String>('code'))
          .get();
      final code = formatCustomerCode(ledgerCodePrefix,
          nextCustomerSequence(existing, ledgerCodePrefix), ledgerCodeDigits);
      final id = newId();
      await db.into(db.ledgerEntries).insert(
          _companion(d).copyWith(id: Value(id), code: Value(code)));
      return (await getById(id))!;
    });
  }

  Future<void> update(String id, LedgerDraft d) {
    if (!(d.amount > 0)) {
      throw ArgumentError.value(d.amount, 'amount', 'must be more than 0');
    }
    return (db.update(db.ledgerEntries)..where((e) => e.id.equals(id))).write(
      _companion(d).copyWith(
        updatedAt: Value(nowUtcIso()),
        deviceId: Value(DeviceIdHolder.value),
      ),
    );
  }

  Future<void> softDelete(String id) =>
      (db.update(db.ledgerEntries)..where((e) => e.id.equals(id))).write(
        LedgerEntriesCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> restore(String id) =>
      (db.update(db.ledgerEntries)..where((e) => e.id.equals(id))).write(
        LedgerEntriesCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  // ---- Exchange rates ----

  /// Newest first.
  Stream<List<ExchangeRate>> watchRates() => (db.select(db.exchangeRates)
        ..where((r) => r.deletedAt.isNull())
        ..orderBy([
          (r) => OrderingTerm.desc(r.rateDate),
          (r) => OrderingTerm.desc(r.createdAt),
        ]))
      .watch();

  /// The current rate (newest date), or null.
  Stream<ExchangeRate?> watchCurrentRate() =>
      watchRates().map((list) => list.isEmpty ? null : list.first);

  Future<ExchangeRate?> currentRate() async {
    final list = await (db.select(db.exchangeRates)
          ..where((r) => r.deletedAt.isNull())
          ..orderBy([
            (r) => OrderingTerm.desc(r.rateDate),
            (r) => OrderingTerm.desc(r.createdAt),
          ])
          ..limit(1))
        .get();
    return list.isEmpty ? null : list.first;
  }

  Future<void> addRate(String date, double sdgPerUsd, {String? notes}) {
    if (!(sdgPerUsd > 0)) {
      throw ArgumentError.value(sdgPerUsd, 'sdgPerUsd', 'must be more than 0');
    }
    return db.into(db.exchangeRates).insert(ExchangeRatesCompanion.insert(
          rateDate: date,
          sdgPerUsd: sdgPerUsd,
          notes: Value(_blankToNull(notes)),
        ));
  }

  Future<void> deleteRate(String id) =>
      (db.update(db.exchangeRates)..where((r) => r.id.equals(id))).write(
        ExchangeRatesCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  Future<void> restoreRate(String id) =>
      (db.update(db.exchangeRates)..where((r) => r.id.equals(id))).write(
        ExchangeRatesCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );
}
