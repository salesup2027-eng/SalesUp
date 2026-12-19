import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart' show escapeLike;
import '../../core/ids.dart';
import '../../core/reminders.dart';
import '../db/database.dart';

/// One reminder with the customer columns the list needs.
class ReminderListItem {
  const ReminderListItem({
    required this.reminder,
    this.customerName,
    this.customerCode,
    this.customerPhone,
    this.customerWhatsapp,
  });

  final Reminder reminder;
  final String? customerName;
  final String? customerCode;
  final String? customerPhone;

  /// The customer's WhatsApp number (blank = use [customerPhone]).
  final String? customerWhatsapp;

  ReminderKind get kind => ReminderKind.fromCode(reminder.kind);
  DateTime get due => wallClock(reminder.dueDate, reminder.dueTime);
  bool get isDone => reminder.status == ReminderStatus.done;

  ReminderBucket bucket(DateTime now) => bucketFor(
        dueDate: reminder.dueDate,
        dueTime: reminder.dueTime,
        status: reminder.status,
        now: now,
      );
}

/// Filters for the reminders list.
class ReminderFilter {
  const ReminderFilter({
    this.bucket,
    this.kind,
    this.customerId,
    this.search = '',
  });

  /// null = all open reminders.
  final ReminderBucket? bucket;
  final ReminderKind? kind;
  final String? customerId;
  final String search;

  ReminderFilter copyWith({
    ReminderBucket? Function()? bucket,
    ReminderKind? Function()? kind,
    String? search,
  }) =>
      ReminderFilter(
        bucket: bucket != null ? bucket() : this.bucket,
        kind: kind != null ? kind() : this.kind,
        customerId: customerId,
        search: search ?? this.search,
      );
}

/// Home summary: open reminders by bucket and payment totals.
class ReminderSummary {
  const ReminderSummary({
    this.overdue = 0,
    this.today = 0,
    this.upcoming = 0,
    this.upcomingPayments = 0,
    this.upcomingPaymentTotals = const {},
    this.overduePayments = 0,
    this.overduePaymentTotals = const {},
  });

  final int overdue;
  final int today;
  final int upcoming;
  final int upcomingPayments;

  /// Currency → total of open payment reminders not yet due.
  final Map<String, double> upcomingPaymentTotals;
  final int overduePayments;
  final Map<String, double> overduePaymentTotals;
}

/// Editable reminder fields.
class ReminderDraft {
  const ReminderDraft({
    required this.kind,
    required this.dueDate,
    required this.dueTime,
    this.customerId,
    this.title,
    this.location,
    this.amount,
    this.currency,
    this.notes,
    this.repeat = RepeatRule.none,
    this.alerts = defaultAlerts,
    this.interactionId,
  });

  final ReminderKind kind;
  final String dueDate;
  final String dueTime;
  final String? customerId;
  final String? title;
  final String? location;
  final double? amount;
  final String? currency;
  final String? notes;
  final RepeatRule repeat;
  final List<int> alerts;
  final String? interactionId;
}

String? _blank(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

class RemindersDao {
  RemindersDao(this.db);
  final AppDatabase db;

  static const _select = '''
SELECT r.*,
  c.name AS cust_name, c.code AS cust_code,
  c.phone AS cust_phone, c.whatsapp AS cust_whatsapp
FROM reminders r
LEFT JOIN customers c ON c.id = r.customer_id''';

  static const _dueExpr = "(r.due_date || 'T' || r.due_time)";

  ReminderListItem _map(QueryRow row) => ReminderListItem(
        reminder: db.reminders.map(row.data),
        customerName: row.data['cust_name'] as String?,
        customerCode: row.data['cust_code'] as String?,
        customerPhone: row.data['cust_phone'] as String?,
        customerWhatsapp: row.data['cust_whatsapp'] as String?,
      );

  Selectable<ReminderListItem> _query(String sql, List<Variable<Object>> vars) =>
      db
          .customSelect(sql,
              variables: vars, readsFrom: {db.reminders, db.customers})
          .map(_map);

  /// Reminders for [f]. [now] is the Khartoum wall clock.
  Selectable<ReminderListItem> list(ReminderFilter f, DateTime now) {
    final nowIso = wallClockIso(now);
    final today = isoDate(now);
    final where = <String>['r.deleted_at IS NULL'];
    final vars = <Variable<Object>>[];

    switch (f.bucket) {
      case null:
        where.add("r.status = 'open'");
      case ReminderBucket.overdue:
        where.add("r.status = 'open' AND $_dueExpr <= ?");
        vars.add(Variable.withString(nowIso));
      case ReminderBucket.today:
        where.add("r.status = 'open' AND r.due_date = ? AND $_dueExpr > ?");
        vars
          ..add(Variable.withString(today))
          ..add(Variable.withString(nowIso));
      case ReminderBucket.upcoming:
        where.add("r.status = 'open' AND r.due_date > ?");
        vars.add(Variable.withString(today));
      case ReminderBucket.done:
        where.add("r.status = 'done'");
    }
    if (f.kind != null) {
      where.add('r.kind = ?');
      vars.add(Variable.withString(f.kind!.code));
    }
    if (f.customerId != null) {
      where.add('r.customer_id = ?');
      vars.add(Variable.withString(f.customerId!));
    }
    final term = f.search.trim().toLowerCase();
    if (term.isNotEmpty) {
      final like = '%${escapeLike(term)}%';
      where.add("(LOWER(IFNULL(c.name, '')) LIKE ? ESCAPE '\\' "
          "OR LOWER(IFNULL(r.title, '')) LIKE ? ESCAPE '\\' "
          "OR LOWER(IFNULL(r.notes, '')) LIKE ? ESCAPE '\\')");
      vars.addAll(List.filled(3, Variable.withString(like)));
    }
    final order = f.bucket == ReminderBucket.done
        ? 'r.done_at DESC'
        : '$_dueExpr ASC, r.seq ASC';
    return _query(
        '$_select\nWHERE ${where.join(' AND ')}\nORDER BY $order', vars);
  }

  Stream<List<ReminderListItem>> watchList(ReminderFilter f, DateTime now) =>
      list(f, now).watch();

  /// Every reminder (open and done, deleted excluded), for the Excel
  /// workbook export.
  Future<List<ReminderListItem>> allForExport() => _query(
      '$_select\nWHERE r.deleted_at IS NULL\nORDER BY $_dueExpr ASC',
      const []).get();

  /// Open reminders whose alerts may still fire (for scheduling).
  Future<List<ReminderListItem>> openReminders() => _query(
      "$_select\nWHERE r.deleted_at IS NULL AND r.status = 'open'\n"
      'ORDER BY $_dueExpr ASC',
      const []).get();

  Future<ReminderListItem?> getItem(String id) => _query(
      '$_select\nWHERE r.id = ?', [Variable.withString(id)]).getSingleOrNull();

  Future<ReminderListItem?> getItemBySeq(int seq) => _query(
          '$_select\nWHERE r.seq = ? AND r.deleted_at IS NULL',
          [Variable.withInt(seq)])
      .getSingleOrNull();

  Future<Reminder?> getById(String id) =>
      (db.select(db.reminders)..where((r) => r.id.equals(id)))
          .getSingleOrNull();

  /// Home counts and payment totals.
  Stream<ReminderSummary> watchSummary(DateTime now,
      {String defaultCurrency = 'SDG'}) {
    final nowIso = wallClockIso(now);
    final today = isoDate(now);
    return db
        .customSelect(
          'SELECT r.kind, r.due_date, r.due_time, r.amount, r.currency '
          "FROM reminders r WHERE r.deleted_at IS NULL AND r.status = 'open'",
          readsFrom: {db.reminders},
        )
        .watch()
        .map((rows) {
      var overdue = 0, todayCount = 0, upcoming = 0;
      var upcomingPayments = 0, overduePayments = 0;
      final upcomingAmounts = <(double?, String?)>[];
      final overdueAmounts = <(double?, String?)>[];
      for (final r in rows) {
        final date = r.read<String>('due_date');
        final due = '${date}T${r.read<String>('due_time')}';
        final isPayment = r.read<String>('kind') == ReminderKind.payment.code;
        final amount = (r.readNullable<double>('amount'), r.readNullable<String>('currency'));
        if (due.compareTo(nowIso) <= 0) {
          overdue++;
          if (isPayment) {
            overduePayments++;
            overdueAmounts.add(amount);
          }
        } else {
          if (date == today) {
            todayCount++;
          } else {
            upcoming++;
          }
          if (isPayment) {
            upcomingPayments++;
            upcomingAmounts.add(amount);
          }
        }
      }
      return ReminderSummary(
        overdue: overdue,
        today: todayCount,
        upcoming: upcoming,
        upcomingPayments: upcomingPayments,
        upcomingPaymentTotals:
            totalsByCurrency(upcomingAmounts, defaultCurrency: defaultCurrency),
        overduePayments: overduePayments,
        overduePaymentTotals:
            totalsByCurrency(overdueAmounts, defaultCurrency: defaultCurrency),
      );
    });
  }

  Future<int> _nextSeq() => db
      .customSelect('SELECT IFNULL(MAX(seq), 0) + 1 AS n FROM reminders')
      .map((r) => r.read<int>('n'))
      .getSingle();

  RemindersCompanion _fields(ReminderDraft d) => RemindersCompanion(
        customerId: Value(d.customerId),
        kind: Value(d.kind.code),
        title: Value(_blank(d.title)),
        dueDate: Value(d.dueDate),
        dueTime: Value(d.dueTime),
        location:
            Value(d.kind == ReminderKind.meeting ? _blank(d.location) : null),
        amount: Value(d.kind == ReminderKind.payment ? d.amount : null),
        currency: Value(d.kind == ReminderKind.payment ? d.currency : null),
        notes: Value(_blank(d.notes)),
        repeat: Value(d.repeat.code),
        alerts: Value(formatAlerts(d.alerts)),
        interactionId: Value(d.interactionId),
      );

  Future<Reminder> insert(ReminderDraft d, {String? parentId}) {
    return db.transaction(() async {
      final id = newId();
      await db.into(db.reminders).insert(_fields(d).copyWith(
            id: Value(id),
            seq: Value(await _nextSeq()),
            parentId: Value(parentId),
          ));
      return (await getById(id))!;
    });
  }

  Future<void> _write(String id, RemindersCompanion c) =>
      (db.update(db.reminders)..where((r) => r.id.equals(id))).write(
        c.copyWith(
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  /// Saving an edit also clears a snooze (the new time is the one that
  /// counts).
  Future<void> update(String id, ReminderDraft d) =>
      _write(id, _fields(d).copyWith(snoozedUntil: const Value(null)));

  /// Marks [id] done. For a repeating reminder the next occurrence is
  /// created (same time, notes and alerts) and returned.
  Future<Reminder?> markDone(String id) {
    return db.transaction(() async {
      final r = await getById(id);
      if (r == null || r.status == ReminderStatus.done) return null;
      await _write(
          id,
          RemindersCompanion(
            status: const Value(ReminderStatus.done),
            doneAt: Value(nowUtcIso()),
            snoozedUntil: const Value(null),
          ));
      final rule = RepeatRule.fromCode(r.repeat);
      final next = nextOccurrence(r.dueDate, rule);
      if (next == null) return null;
      return insert(
        ReminderDraft(
          kind: ReminderKind.fromCode(r.kind),
          dueDate: next,
          dueTime: r.dueTime,
          customerId: r.customerId,
          title: r.title,
          location: r.location,
          amount: r.amount,
          currency: r.currency,
          notes: r.notes,
          repeat: rule,
          alerts: parseAlerts(r.alerts),
        ),
        parentId: r.id,
      );
    });
  }

  /// Back to open (Undo of Done). Removes the repeat created by [markDone].
  Future<void> reopen(String id, {String? createdNextId}) {
    return db.transaction(() async {
      await _write(
          id,
          const RemindersCompanion(
            status: Value(ReminderStatus.open),
            doneAt: Value(null),
          ));
      if (createdNextId != null) {
        await _write(createdNextId,
            RemindersCompanion(deletedAt: Value(nowUtcIso())));
      }
    });
  }

  Future<void> snooze(String id, DateTime until) => _write(
      id, RemindersCompanion(snoozedUntil: Value(wallClockIso(until))));

  Future<void> reschedule(String id, String dueDate, String dueTime) => _write(
      id,
      RemindersCompanion(
        dueDate: Value(dueDate),
        dueTime: Value(dueTime),
        snoozedUntil: const Value(null),
        status: const Value(ReminderStatus.open),
        doneAt: const Value(null),
      ));

  /// Links a payment reminder to the ledger payment that collected it.
  Future<void> setLedgerEntry(String id, String? ledgerEntryId) =>
      _write(id, RemindersCompanion(ledgerEntryId: Value(ledgerEntryId)));

  Future<void> softDelete(String id) =>
      _write(id, RemindersCompanion(deletedAt: Value(nowUtcIso())));

  Future<void> restore(String id) =>
      _write(id, const RemindersCompanion(deletedAt: Value(null)));
}
