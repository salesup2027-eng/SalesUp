import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../../core/customer_code.dart' show escapeLike;
import '../../core/followup.dart';
import '../../core/ids.dart';
import '../db/database.dart';

/// Attachment kinds (attachments.kind).
abstract final class AttachmentKinds {
  static const voiceNote = 'voice_note';
  static const photo = 'photo';
  static const link = 'link';
}

/// Which follow-ups the list shows. Queue bounds are `YYYY-MM-DD`
/// (inclusive, null = open); when [openOnly] is set only rows whose status is
/// not Closed and that have a next follow-up are shown (the Overdue / Today /
/// This week queues).
class InteractionFilter {
  const InteractionFilter({
    this.from,
    this.to,
    this.statusIds = const {},
    this.outcomeIds = const {},
    this.typeIds = const {},
    this.overdueOnly = false,
    this.customerId,
    this.search = '',
  });

  /// Contact date range (occurred_on), inclusive.
  final String? from;
  final String? to;
  final Set<String> statusIds;
  final Set<String> outcomeIds;
  final Set<String> typeIds;
  final bool overdueOnly;
  final String? customerId;
  final String search;

  int get activeCount =>
      (from != null || to != null ? 1 : 0) +
      statusIds.length +
      outcomeIds.length +
      typeIds.length +
      (overdueOnly ? 1 : 0);

  bool get isActive => activeCount > 0 || search.trim().isNotEmpty;

  InteractionFilter copyWith({
    String? Function()? from,
    String? Function()? to,
    Set<String>? statusIds,
    Set<String>? outcomeIds,
    Set<String>? typeIds,
    bool? overdueOnly,
    String? Function()? customerId,
    String? search,
  }) =>
      InteractionFilter(
        from: from != null ? from() : this.from,
        to: to != null ? to() : this.to,
        statusIds: statusIds ?? this.statusIds,
        outcomeIds: outcomeIds ?? this.outcomeIds,
        typeIds: typeIds ?? this.typeIds,
        overdueOnly: overdueOnly ?? this.overdueOnly,
        customerId: customerId != null ? customerId() : this.customerId,
        search: search ?? this.search,
      );

  /// Same filter without the user's choices (keeps the customer).
  InteractionFilter cleared() => InteractionFilter(customerId: customerId);
}

/// Next-follow-up bounds of a queue (Overdue / Today / This week); null
/// fields = the whole log.
class FollowUpQueueBounds {
  const FollowUpQueueBounds({this.from, this.to, this.openOnly = false});
  final String? from;
  final String? to;
  final bool openOnly;
}

/// One row of the follow-up log, with the joined labels.
class InteractionListItem {
  const InteractionListItem({
    required this.interaction,
    required this.customerName,
    required this.customerCode,
    this.customerPhone,
    this.typeCode,
    this.typeEn,
    this.typeAr,
    this.outcomeCode,
    this.outcomeEn,
    this.outcomeAr,
    this.statusCode,
    this.statusEn,
    this.statusAr,
    this.voiceNotes = 0,
  });

  final Interaction interaction;
  final String customerName;
  final String customerCode;
  final String? customerPhone;
  final String? typeCode;
  final String? typeEn;
  final String? typeAr;
  final String? outcomeCode;
  final String? outcomeEn;
  final String? outcomeAr;
  final String? statusCode;
  final String? statusEn;
  final String? statusAr;
  final int voiceNotes;

  bool get isClosed => statusCode == 'CLOSED';

  bool isOverdue(String today) => isFollowUpOverdue(
        nextFollowUp: interaction.nextFollowUp,
        statusCode: statusCode,
        refDate: today,
      );
}

/// Counts for the queue chips on the Follow-ups tab (open rows only).
class QueueCounts {
  const QueueCounts({this.overdue = 0, this.today = 0, this.thisWeek = 0});
  final int overdue;
  final int today;
  final int thisWeek;
}

/// A voice note to save with an interaction: a new file ([existingId] null)
/// or one that is already stored.
class VoiceNoteDraft {
  const VoiceNoteDraft({
    required this.path,
    this.durationMs,
    this.existingId,
  });

  /// Relative to the app's storage folder, e.g. `voice_notes/<id>.m4a`.
  final String path;
  final int? durationMs;
  final String? existingId;

  bool get isNew => existingId == null;
}

/// Editable interaction fields (Excel Follow-Up Log B–N; A is assigned).
class InteractionDraft {
  const InteractionDraft({
    required this.customerId,
    required this.occurredOn,
    required this.statusId,
    this.occurredTime,
    this.contactTypeId,
    this.subject,
    this.conversation,
    this.outcomeId,
    this.nextAction,
    this.nextFollowUp,
    this.reminderAt,
    this.handledBy,
  });

  final String customerId;
  final String occurredOn;
  final String? occurredTime;
  final String? contactTypeId;
  final String? subject;
  final String? conversation;
  final String? outcomeId;
  final String statusId;
  final String? nextAction;
  final String? nextFollowUp;
  final String? reminderAt;
  final String? handledBy;
}

String? _blankToNull(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

class InteractionsDao {
  InteractionsDao(this.db);
  final AppDatabase db;

  static const _escape = r"ESCAPE '\'";

  static const _selectList = '''
SELECT i.*,
  c.name AS cust_name,
  c.code AS cust_code,
  c.phone AS cust_phone,
  t.code AS type_code, t.label_en AS type_en, t.label_ar AS type_ar,
  o.code AS outcome_code, o.label_en AS outcome_en, o.label_ar AS outcome_ar,
  s.code AS status_code, s.label_en AS status_en, s.label_ar AS status_ar,
  (SELECT COUNT(*) FROM attachments a
     WHERE a.interaction_id = i.id AND a.deleted_at IS NULL
       AND a.kind = 'voice_note') AS voice_notes
FROM interactions i
JOIN customers c ON c.id = i.customer_id
LEFT JOIN lookups t ON t.id = i.contact_type_id
LEFT JOIN lookups o ON o.id = i.outcome_id
LEFT JOIN lookups s ON s.id = i.status_id''';

  InteractionListItem _toItem(QueryRow row) {
    final d = row.data;
    return InteractionListItem(
      interaction: db.interactions.map(d),
      customerName: (d['cust_name'] as String?) ?? '',
      customerCode: (d['cust_code'] as String?) ?? '',
      customerPhone: d['cust_phone'] as String?,
      typeCode: d['type_code'] as String?,
      typeEn: d['type_en'] as String?,
      typeAr: d['type_ar'] as String?,
      outcomeCode: d['outcome_code'] as String?,
      outcomeEn: d['outcome_en'] as String?,
      outcomeAr: d['outcome_ar'] as String?,
      statusCode: d['status_code'] as String?,
      statusEn: d['status_en'] as String?,
      statusAr: d['status_ar'] as String?,
      voiceNotes: (d['voice_notes'] as int?) ?? 0,
    );
  }

  static String _placeholders(int n) => List.filled(n, '?').join(', ');

  /// The follow-up log. [today] (`YYYY-MM-DD`) is the overdue reference.
  Stream<List<InteractionListItem>> watchList(
    InteractionFilter f, {
    required String today,
    FollowUpQueueBounds queue = const FollowUpQueueBounds(),
    int? limit,
  }) {
    final where = <String>['i.deleted_at IS NULL', 'c.deleted_at IS NULL'];
    final vars = <Variable<Object>>[];

    if (queue.openOnly) {
      where.add("IFNULL(s.code, '') <> 'CLOSED'");
      where.add("i.next_follow_up IS NOT NULL AND i.next_follow_up <> ''");
      if (queue.from != null) {
        where.add('i.next_follow_up >= ?');
        vars.add(Variable.withString(queue.from!));
      }
      if (queue.to != null) {
        where.add('i.next_follow_up <= ?');
        vars.add(Variable.withString(queue.to!));
      }
    }
    if (f.customerId != null) {
      where.add('i.customer_id = ?');
      vars.add(Variable.withString(f.customerId!));
    }
    if (f.from != null) {
      where.add('i.occurred_on >= ?');
      vars.add(Variable.withString(f.from!));
    }
    if (f.to != null) {
      where.add('i.occurred_on <= ?');
      vars.add(Variable.withString(f.to!));
    }
    if (f.statusIds.isNotEmpty) {
      where.add('i.status_id IN (${_placeholders(f.statusIds.length)})');
      vars.addAll(f.statusIds.map(Variable.withString));
    }
    if (f.outcomeIds.isNotEmpty) {
      where.add('i.outcome_id IN (${_placeholders(f.outcomeIds.length)})');
      vars.addAll(f.outcomeIds.map(Variable.withString));
    }
    if (f.typeIds.isNotEmpty) {
      where.add('i.contact_type_id IN (${_placeholders(f.typeIds.length)})');
      vars.addAll(f.typeIds.map(Variable.withString));
    }
    if (f.overdueOnly) {
      where.add("IFNULL(s.code, '') <> 'CLOSED'");
      where.add("i.next_follow_up IS NOT NULL AND i.next_follow_up <> ''");
      where.add('i.next_follow_up < ?');
      vars.add(Variable.withString(today));
    }
    final term = f.search.trim();
    if (term.isNotEmpty) {
      final like = '%${escapeLike(term.toLowerCase())}%';
      final cols = [
        'LOWER(c.name)',
        'LOWER(c.code)',
        "LOWER(IFNULL(i.subject, ''))",
        "LOWER(IFNULL(i.conversation, ''))",
        "LOWER(IFNULL(i.next_action, ''))",
      ];
      where.add('(${cols.map((c) => '$c LIKE ? $_escape').join(' OR ')})');
      for (var n = 0; n < cols.length; n++) {
        vars.add(Variable.withString(like));
      }
    }

    final order = queue.openOnly
        ? 'i.next_follow_up ASC, i.occurred_on DESC, i.log_no DESC'
        : "i.occurred_on DESC, IFNULL(i.occurred_time, '') DESC, "
            'i.log_no DESC';
    final lim = limit != null ? '\nLIMIT $limit' : '';
    return db
        .customSelect(
          '$_selectList\nWHERE ${where.join(' AND ')}\nORDER BY $order$lim',
          variables: vars,
          readsFrom: {db.interactions, db.customers, db.lookups, db.attachments},
        )
        .watch()
        .map((rows) => [for (final r in rows) _toItem(r)]);
  }

  /// Open follow-ups per queue: overdue (< today), today, today..[weekEnd].
  Stream<QueueCounts> watchQueueCounts(
      {required String today, required String weekEnd}) {
    const sql = '''
SELECT
  COUNT(CASE WHEN i.next_follow_up < ? THEN 1 END) AS overdue,
  COUNT(CASE WHEN i.next_follow_up = ? THEN 1 END) AS due_today,
  COUNT(CASE WHEN i.next_follow_up >= ? AND i.next_follow_up <= ? THEN 1 END)
    AS this_week
FROM interactions i
JOIN customers c ON c.id = i.customer_id AND c.deleted_at IS NULL
LEFT JOIN lookups s ON s.id = i.status_id
WHERE i.deleted_at IS NULL
  AND IFNULL(s.code, '') <> 'CLOSED'
  AND i.next_follow_up IS NOT NULL AND i.next_follow_up <> ''
''';
    return db
        .customSelect(sql, variables: [
          Variable.withString(today),
          Variable.withString(today),
          Variable.withString(today),
          Variable.withString(weekEnd),
        ], readsFrom: {
          db.interactions,
          db.customers,
          db.lookups
        })
        .watchSingle()
        .map((r) => QueueCounts(
              overdue: r.read<int>('overdue'),
              today: r.read<int>('due_today'),
              thisWeek: r.read<int>('this_week'),
            ));
  }

  Future<Interaction?> getById(String id) =>
      (db.select(db.interactions)..where((i) => i.id.equals(id)))
          .getSingleOrNull();

  Future<List<Attachment>> getAttachments(String interactionId,
          {String kind = AttachmentKinds.voiceNote}) =>
      (db.select(db.attachments)
            ..where((a) =>
                a.interactionId.equals(interactionId) &
                a.kind.equals(kind) &
                a.deletedAt.isNull())
            ..orderBy([(a) => OrderingTerm.asc(a.createdAt)]))
          .get();

  /// Next log number: one more than the highest ever used (deleted rows
  /// included), so a number is never reused.
  Future<int> _nextLogNo() async {
    final row = await db
        .customSelect('SELECT IFNULL(MAX(log_no), 0) + 1 AS n FROM interactions')
        .getSingle();
    return row.read<int>('n');
  }

  InteractionsCompanion _fields(InteractionDraft d) => InteractionsCompanion(
        customerId: Value(d.customerId),
        occurredOn: Value(d.occurredOn),
        occurredTime: Value(_blankToNull(d.occurredTime)),
        contactTypeId: Value(d.contactTypeId),
        subject: Value(_blankToNull(d.subject)),
        conversation: Value(_blankToNull(d.conversation)),
        outcomeId: Value(d.outcomeId),
        statusId: Value(d.statusId),
        nextAction: Value(_blankToNull(d.nextAction)),
        nextFollowUp: Value(_blankToNull(d.nextFollowUp)),
        reminderAt: Value(_blankToNull(d.reminderAt)),
        handledBy: Value(_blankToNull(d.handledBy)),
      );

  Future<void> _addVoiceNotes(String interactionId, List<VoiceNoteDraft> notes) async {
    for (final n in notes.where((n) => n.isNew)) {
      await db.into(db.attachments).insert(AttachmentsCompanion.insert(
            interactionId: interactionId,
            kind: AttachmentKinds.voiceNote,
            pathOrUrl: n.path,
            durationMs: Value(n.durationMs),
          ));
    }
  }

  /// Inserts an interaction with the next log number and its new voice
  /// notes, in one transaction. Returns the new row.
  Future<Interaction> insert(InteractionDraft d,
      {List<VoiceNoteDraft> voiceNotes = const []}) {
    return db.transaction(() async {
      final id = newId();
      final logNo = await _nextLogNo();
      await db.into(db.interactions).insert(
            _fields(d).copyWith(id: Value(id), logNo: Value(logNo)),
          );
      await _addVoiceNotes(id, voiceNotes);
      return (await getById(id))!;
    });
  }

  /// Updates the fields, adds new voice notes and soft-deletes the stored
  /// ones listed in [removedAttachmentIds].
  Future<void> update(
    String id,
    InteractionDraft d, {
    List<VoiceNoteDraft> voiceNotes = const [],
    Set<String> removedAttachmentIds = const {},
  }) {
    return db.transaction(() async {
      await (db.update(db.interactions)..where((i) => i.id.equals(id))).write(
        _fields(d).copyWith(
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );
      await _addVoiceNotes(id, voiceNotes);
      if (removedAttachmentIds.isNotEmpty) {
        await (db.update(db.attachments)
              ..where((a) => a.id.isIn(removedAttachmentIds)))
            .write(AttachmentsCompanion(
          deletedAt: Value(nowUtcIso()),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ));
      }
    });
  }

  /// Quick status change from the list.
  Future<void> setStatus(String id, String statusId) =>
      (db.update(db.interactions)..where((i) => i.id.equals(id))).write(
        InteractionsCompanion(
          statusId: Value(statusId),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );

  /// Soft delete (or restore with [deleted] false). Voice notes stay linked
  /// and come back with the interaction.
  Future<void> setDeleted(String id, {required bool deleted}) =>
      (db.update(db.interactions)..where((i) => i.id.equals(id))).write(
        InteractionsCompanion(
          deletedAt: Value(deleted ? nowUtcIso() : null),
          updatedAt: Value(nowUtcIso()),
          deviceId: Value(DeviceIdHolder.value),
        ),
      );
}
