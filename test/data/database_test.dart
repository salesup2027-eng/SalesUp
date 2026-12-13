import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/settings_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/repositories/customer_repository.dart';
import 'package:salesup/data/repositories/settings_repository.dart';

void main() {
  late AppDatabase db;
  late CustomerRepository repo;
  late SettingsRepository settings;
  late LookupsDao lookups;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    settings = SettingsRepository(SettingsDao(db));
    repo = CustomerRepository(CustomersDao(db), settings);
    lookups = LookupsDao(db);
  });

  tearDown(() => db.close());

  Future<String> lookupId(String type, String code) async =>
      (await lookups.getByCode(type, code))!.id;

  Future<List<CustomerListItem>> list([CustomerFilter f = const CustomerFilter()]) =>
      repo.watchList(f).first;

  test('seeds every list from the Lists sheet', () async {
    expect((await lookups.getByType(LookupTypes.contactType)).length, 7);
    expect((await lookups.getByType(LookupTypes.outcome)).length, 9);
    expect((await lookups.getByType(LookupTypes.status)).length, 3);
    expect((await lookups.getByType(LookupTypes.category)).length, 6);
    expect((await lookups.getByType(LookupTypes.source)).length, 6);
    final statuses = await lookups.getByType(LookupTypes.status);
    expect(statuses.map((s) => s.labelEn), ['Open', 'In Progress', 'Closed']);
    expect(statuses.every((s) => s.labelAr.isNotEmpty), isTrue);
  });

  test('settings defaults for all nine decisions', () async {
    final s = await settings.get();
    expect(s.workingDays, {6, 7, 1, 2, 3, 4});
    expect(s.weekStart, DateTime.saturday);
    expect(s.weekLength, 7);
    expect(s.monthlyBreakdown, 'calendar_blocks');
    expect(s.conversionMethod, 'simple');
    expect(s.ledgerSort, 'newest');
    expect(s.handledByMode, 'free_text');
    expect(s.reminderTime, '09:00');
    expect(s.digestTime, '08:00');
    expect(s.digestEnabled, isTrue);
    expect(s.dictationLocales, ['ar-SA', 'en-US']);
    expect(s.dictationDefault, 'ar-SA');
    expect(s.codes.prefix, 'C-');
    expect(s.codes.digits, 4);
    expect(s.codes.prefixByCategory, isFalse);
    expect(s['device_id'], isNotEmpty);
  });

  test('20 customers get unique sequential codes; deleted codes are not reused',
      () async {
    final created = <Customer>[];
    for (var i = 1; i <= 20; i++) {
      created.add(await repo.create(CustomerDraft(name: 'Customer $i')));
    }
    expect(created.map((c) => c.code).toList(),
        [for (var i = 1; i <= 20; i++) 'C-${i.toString().padLeft(4, '0')}']);
    expect(created.every((c) => c.dateAdded != null), isTrue);

    await repo.delete(created.last.id);
    final next = await repo.create(const CustomerDraft(name: 'After delete'));
    expect(next.code, 'C-0021');
  });

  test('code prefix and per-category prefix (new customers only)', () async {
    final a = await repo.create(const CustomerDraft(name: 'A'));
    await settings.set(SettingKeys.prefixByCategory, 'true');
    await settings.setCategoryPrefixes({'GENSETS': 'G-'});
    final gensets = await lookupId(LookupTypes.category, 'GENSETS');
    final g = await repo.create(CustomerDraft(name: 'G', categoryId: gensets));
    final b = await repo.create(const CustomerDraft(name: 'B'));
    await settings.set(SettingKeys.customerCodePrefix, 'K-');
    await settings.set(SettingKeys.codeDigits, '3');
    final k = await repo.create(const CustomerDraft(name: 'K'));

    expect(a.code, 'C-0001');
    expect(g.code, 'G-0001');
    expect(b.code, 'C-0002');
    expect(k.code, 'K-001');
    expect((await repo.getById(a.id))!.code, 'C-0001');
  });

  test('search by name, phone, company and code; filters', () async {
    final gensets = await lookupId(LookupTypes.category, 'GENSETS');
    final solar = await lookupId(LookupTypes.category, 'SOLAR');
    final referral = await lookupId(LookupTypes.source, 'REFERRAL');
    await repo.create(CustomerDraft(
        name: 'Osman Hassan',
        phone: '+249912000001',
        phoneRaw: '+249 912 000 001',
        company: 'Abu Hamad Gold Mining Co.',
        city: 'Abu Hamad',
        categoryId: gensets,
        sourceId: referral));
    await repo.create(CustomerDraft(
        name: 'Fatima Ali',
        phone: '+249912000002',
        company: 'Port Sudan Cold Store',
        city: 'Port Sudan',
        categoryId: solar));
    await repo.create(const CustomerDraft(name: 'فاطمة محمد', city: 'Port Sudan'));

    Future<List<String>> names(CustomerFilter f) async =>
        (await list(f)).map((e) => e.customer.name).toList();

    expect(await names(const CustomerFilter(search: 'osman')), ['Osman Hassan']);
    expect(await names(const CustomerFilter(search: '0912 000 002')), ['Fatima Ali']);
    expect(await names(const CustomerFilter(search: 'cold store')), ['Fatima Ali']);
    expect(await names(const CustomerFilter(search: 'c-0001')), ['Osman Hassan']);
    expect(await names(const CustomerFilter(search: 'فاطمة')), ['فاطمة محمد']);
    expect(await names(const CustomerFilter(search: '%')), isEmpty);
    expect(await names(CustomerFilter(categoryIds: {gensets})), ['Osman Hassan']);
    expect(await names(CustomerFilter(sourceIds: {referral})), ['Osman Hassan']);
    expect(await names(const CustomerFilter(city: 'Port Sudan')),
        ['Fatima Ali', 'فاطمة محمد']);
    expect(await repo.watchCities().first, ['Abu Hamad', 'Port Sudan']);
  });

  test('edit, soft delete hides, restore brings back', () async {
    final c = await repo.create(const CustomerDraft(name: 'Yousif'));
    await repo.update(c.id, const CustomerDraft(name: 'Yousif Ibrahim', city: 'Gedaref'));
    expect((await repo.getById(c.id))!.city, 'Gedaref');
    expect((await list()).single.customer.name, 'Yousif Ibrahim');

    await repo.delete(c.id);
    expect(await list(), isEmpty);
    expect((await repo.getById(c.id))!.deletedAt, isNotNull);

    await repo.restore(c.id);
    expect((await list()).single.customer.id, c.id);
  });

  test('duplicate phone detection ignores self and deleted customers', () async {
    final a = await repo.create(const CustomerDraft(name: 'A', phone: '+249912000001'));
    expect(await repo.findDuplicatePhone('+249912000001'), isNotNull);
    expect(await repo.findDuplicatePhone('+249912000001', excludeId: a.id), isNull);
    await repo.delete(a.id);
    expect(await repo.findDuplicatePhone('+249912000001'), isNull);
  });

  test('computed stats match Excel J/K/L (closed rows ignored for follow-up)',
      () async {
    final open = await lookupId(LookupTypes.status, 'OPEN');
    final closed = await lookupId(LookupTypes.status, 'CLOSED');
    final order = await lookupId(LookupTypes.outcome, 'ORDER_CONFIRMED');
    final c1 = await repo.create(const CustomerDraft(name: 'C1'));
    final c2 = await repo.create(const CustomerDraft(name: 'C2'));
    await repo.create(const CustomerDraft(name: 'C3 no contacts'));

    var logNo = 0;
    Future<void> log(String customerId, String on, String status,
        {String? next, String? outcome, bool deleted = false}) {
      return db.into(db.interactions).insert(InteractionsCompanion.insert(
            logNo: ++logNo,
            customerId: customerId,
            occurredOn: on,
            statusId: status,
            nextFollowUp: Value(next),
            outcomeId: Value(outcome),
            deletedAt: Value(deleted ? '2026-12-12T00:00:00Z' : null),
          ));
    }

    await log(c1.id, '2026-12-10', open, next: '2026-12-14');
    await log(c1.id, '2026-12-12', closed, next: '2026-12-11', outcome: order);
    await log(c1.id, '2026-12-13', open, next: '2026-12-20');
    await log(c1.id, '2026-12-30', open, next: '2026-12-01', deleted: true);
    await log(c2.id, '2026-12-11', closed, next: '2026-12-09');

    final items = {for (final i in await list()) i.customer.name: i};
    expect(items['C1']!.totalContacts, 3);
    expect(items['C1']!.lastContact, '2026-12-13');
    expect(items['C1']!.nextFollowUp, '2026-12-14');
    expect(items['C1']!.isOverdue('2026-12-15'), isTrue);
    expect(items['C1']!.isOverdue('2026-12-14'), isFalse);
    expect(items['C2']!.totalContacts, 1);
    expect(items['C2']!.nextFollowUp, isNull); // only a Closed row
    expect(items['C2']!.isOverdue('2027-01-01'), isFalse);
    expect(items['C3 no contacts']!.totalContacts, 0);
    expect(items['C3 no contacts']!.lastContact, isNull);

    final stats = await db
        .customSelect('SELECT * FROM v_customer_stats WHERE id = ?',
            variables: [Variable.withString(c1.id)])
        .getSingle();
    expect(stats.data['first_contact'], '2026-12-10');
    expect(stats.data['open_items'], 2);
    expect(stats.data['orders_confirmed'], 1);

    final byNext = await list(const CustomerFilter(sort: CustomerSort.nextFollowUp));
    expect(byNext.first.customer.name, 'C1');
    final byLast = await list(const CustomerFilter(sort: CustomerSort.lastContact));
    expect(byLast.map((e) => e.customer.name).toList(), ['C1', 'C2', 'C3 no contacts']);
  });
}
