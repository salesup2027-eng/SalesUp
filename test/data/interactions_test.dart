import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/interactions_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/settings_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/repositories/customer_repository.dart';
import 'package:salesup/data/repositories/interaction_repository.dart';
import 'package:salesup/data/repositories/settings_repository.dart';
import 'package:salesup/features/followups/providers/followups_providers.dart';
import 'package:salesup/core/periods.dart';

void main() {
  late AppDatabase db;
  late CustomerRepository customers;
  late InteractionRepository repo;
  late SettingsRepository settings;
  late LookupsDao lookups;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    settings = SettingsRepository(SettingsDao(db));
    customers = CustomerRepository(CustomersDao(db), settings);
    repo = InteractionRepository(InteractionsDao(db), settings);
    lookups = LookupsDao(db);
  });

  tearDown(() => db.close());

  Future<String> id(String type, String code) async =>
      (await lookups.getByCode(type, code))!.id;

  const today = '2026-12-15'; // Tuesday

  Future<List<InteractionListItem>> list({
    InteractionFilter filter = const InteractionFilter(),
    FollowUpBucket bucket = FollowUpBucket.all,
  }) =>
      repo
          .watchList(filter,
              today: today, queue: queueBoundsFor(bucket, today))
          .first;

  Future<Interaction> log(
    String customerId, {
    String on = '2026-12-10',
    String status = 'OPEN',
    String? next,
    String? outcome,
    String type = 'PHONE_CALL',
    String? subject,
    List<VoiceNoteDraft> notes = const [],
  }) async =>
      repo.create(
        InteractionDraft(
          customerId: customerId,
          occurredOn: on,
          occurredTime: '10:30',
          statusId: await id(LookupTypes.status, status),
          outcomeId:
              outcome == null ? null : await id(LookupTypes.outcome, outcome),
          contactTypeId: await id(LookupTypes.contactType, type),
          subject: subject,
          nextFollowUp: next,
          handledBy: 'Ahmed',
        ),
        voiceNotes: notes,
      );

  test('30 follow-ups offline: log numbers 1..30, never reused', () async {
    final c = await customers.create(const CustomerDraft(name: 'Osman'));
    final rows = <Interaction>[];
    for (var n = 1; n <= 30; n++) {
      rows.add(await log(c.id, subject: 'Visit $n'));
    }
    expect(rows.map((r) => r.logNo).toList(), [for (var n = 1; n <= 30; n++) n]);
    expect((await list()).length, 30);

    await repo.delete(rows.last.id);
    expect((await list()).length, 29);
    final next = await log(c.id);
    expect(next.logNo, 31);

    await repo.restore(rows.last.id);
    expect((await list()).length, 31);
  });

  test('reminder uses the reminder time setting (default 09:00)', () async {
    final c = await customers.create(const CustomerDraft(name: 'A'));
    final a = await log(c.id, next: '2026-12-20');
    expect(a.reminderAt, '2026-12-20T09:00');
    await settings.set(SettingKeys.reminderTime, '08:15');
    final b = await log(c.id, next: '2026-12-21');
    expect(b.reminderAt, '2026-12-21T08:15');
    final none = await log(c.id);
    expect(none.reminderAt, isNull);
  });

  test('overdue = open, next follow-up before today (matches Excel Log R)',
      () async {
    final c = await customers.create(const CustomerDraft(name: 'C'));
    await log(c.id, next: '2026-12-14', subject: 'late');
    await log(c.id, next: '2026-12-01', status: 'IN_PROGRESS', subject: 'late2');
    await log(c.id, next: '2026-12-01', status: 'CLOSED', subject: 'closed');
    await log(c.id, next: today, subject: 'today');
    await log(c.id, next: '2026-12-17', subject: 'week'); // Thursday
    await log(c.id, next: '2026-12-19', subject: 'next week'); // Saturday
    await log(c.id, subject: 'no date');

    final all = await list();
    final overdue = {
      for (final i in all)
        if (i.isOverdue(today)) i.interaction.subject
    };
    expect(overdue, {'late', 'late2'});

    Future<List<String?>> subjects(FollowUpBucket b) async =>
        (await list(bucket: b)).map((i) => i.interaction.subject).toList();
    expect(await subjects(FollowUpBucket.overdue), ['late2', 'late']);
    expect(await subjects(FollowUpBucket.today), ['today']);
    expect(await subjects(FollowUpBucket.thisWeek), ['today', 'week']);

    final overdueOnly =
        await list(filter: const InteractionFilter(overdueOnly: true));
    expect(overdueOnly.map((i) => i.interaction.subject).toSet(),
        {'late', 'late2'});

    final counts = await repo
        .watchQueueCounts(today: today, weekEnd: '2026-12-18')
        .first;
    expect(counts.overdue, 2);
    expect(counts.today, 1);
    expect(counts.thisWeek, 2);
  });

  test('follow-ups of a deleted customer are hidden', () async {
    final c = await customers.create(const CustomerDraft(name: 'Gone'));
    await log(c.id, next: '2026-12-01');
    await customers.delete(c.id);
    expect(await list(), isEmpty);
    final counts =
        await repo.watchQueueCounts(today: today, weekEnd: '2026-12-18').first;
    expect(counts.overdue, 0);
  });

  test('filters: date range, status, outcome, type, search', () async {
    final a = await customers.create(const CustomerDraft(name: 'Fatima Ali'));
    final b = await customers.create(const CustomerDraft(name: 'Osman Hassan'));
    await log(a.id, on: '2026-12-01', outcome: 'QUOTATION_SENT', subject: 'Genset 100 kVA');
    await log(a.id, on: '2026-12-05', status: 'CLOSED', outcome: 'ORDER_CONFIRMED', type: 'SITE_VISIT');
    await log(b.id, on: '2026-12-09', type: 'WHATSAPP', subject: 'Solar pump');

    Future<List<int>> nos(InteractionFilter f) async =>
        (await list(filter: f)).map((i) => i.interaction.logNo).toList();

    expect(await nos(const InteractionFilter()), [3, 2, 1]); // newest first
    expect(await nos(const InteractionFilter(from: '2026-12-02', to: '2026-12-09')), [3, 2]);
    expect(await nos(InteractionFilter(statusIds: {await id(LookupTypes.status, 'CLOSED')})), [2]);
    expect(await nos(InteractionFilter(outcomeIds: {await id(LookupTypes.outcome, 'QUOTATION_SENT')})), [1]);
    expect(await nos(InteractionFilter(typeIds: {await id(LookupTypes.contactType, 'WHATSAPP')})), [3]);
    expect(await nos(const InteractionFilter(search: 'osman')), [3]);
    expect(await nos(const InteractionFilter(search: 'kva')), [1]);
    expect(await nos(InteractionFilter(customerId: a.id)), [2, 1]);
    expect(await nos(const InteractionFilter(search: '%')), isEmpty);

    final first = (await list()).last;
    expect(first.customerName, 'Fatima Ali');
    expect(first.typeCode, 'PHONE_CALL');
    expect(first.outcomeEn, 'Quotation Sent');
    expect(first.statusAr, 'مفتوح');
  });

  test('quick status change updates the customer stats too', () async {
    final c = await customers.create(const CustomerDraft(name: 'S'));
    final i = await log(c.id, next: '2026-12-01');
    var item = (await customers.watchList(const CustomerFilter()).first).single;
    expect(item.nextFollowUp, '2026-12-01');

    await repo.setStatus(i.id, await id(LookupTypes.status, 'CLOSED'));
    expect((await list()).single.isClosed, isTrue);
    expect((await list()).single.isOverdue(today), isFalse);
    item = (await customers.watchList(const CustomerFilter()).first).single;
    expect(item.nextFollowUp, isNull);
  });

  test('voice notes are saved with the follow-up; delete is soft', () async {
    final c = await customers.create(const CustomerDraft(name: 'V'));
    final i = await log(c.id, notes: const [
      VoiceNoteDraft(path: 'voice_notes/a.m4a', durationMs: 4000),
      VoiceNoteDraft(path: 'voice_notes/b.m4a', durationMs: 9000),
    ]);
    expect((await list()).single.voiceNotes, 2);
    final notes = await repo.getVoiceNotes(i.id);
    expect(notes.map((n) => n.pathOrUrl), ['voice_notes/a.m4a', 'voice_notes/b.m4a']);
    expect(notes.first.kind, AttachmentKinds.voiceNote);
    expect(notes.first.durationMs, 4000);

    await repo.update(
      i.id,
      InteractionDraft(
        customerId: c.id,
        occurredOn: i.occurredOn,
        statusId: i.statusId,
        subject: 'edited',
      ),
      voiceNotes: [
        VoiceNoteDraft(path: notes[1].pathOrUrl, existingId: notes[1].id),
        const VoiceNoteDraft(path: 'voice_notes/c.m4a', durationMs: 1000),
      ],
      removedAttachmentIds: {notes.first.id},
    );
    final after = await repo.getVoiceNotes(i.id);
    expect(after.map((n) => n.pathOrUrl), ['voice_notes/b.m4a', 'voice_notes/c.m4a']);
    expect((await list()).single.interaction.subject, 'edited');
    expect((await list()).single.voiceNotes, 2);
  });

  test('Home counts are per open follow-up', () async {
    final a = await customers.create(const CustomerDraft(name: 'A'));
    final b = await customers.create(const CustomerDraft(name: 'B'));
    await log(a.id, next: '2026-12-10'); // overdue
    await log(a.id, next: '2026-12-11'); // overdue (same customer)
    await log(b.id, next: today); // today
    await log(b.id, next: '2026-12-01', status: 'CLOSED'); // ignored
    final d = await customers
        .watchDashboard(
          today: today,
          weekEnd: '2026-12-18',
          periodFrom: '2026-12-01',
          periodTo: '2026-12-31',
        )
        .first;
    expect(d.overdue, 2);
    expect(d.dueToday, 1);
    expect(d.thisWeek, 1);
    expect(d.dueInPeriod, 3);
    expect(d.totalCustomers, 2);
  });
}
