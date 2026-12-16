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
  late LookupsDao lookups;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = CustomerRepository(
        CustomersDao(db), SettingsRepository(SettingsDao(db)));
    lookups = LookupsDao(db);
  });
  tearDown(() => db.close());

  Future<String> id(String type, String code) async =>
      (await lookups.getByCode(type, code))!.id;

  test('saves and reads every registration field', () async {
    final gensets = await id(LookupTypes.category, 'GENSETS');
    final solar = await id(LookupTypes.category, 'SOLAR');
    final c = await repo.create(CustomerDraft(
      name: 'Red Sea Trading',
      nameAlt: 'البحر الأحمر للتجارة',
      phone: '+249912000001',
      phone2: '+249123000002',
      whatsapp: '+249912000003',
      email: 'info@redsea.example',
      contactPerson: 'Omar',
      jobTitle: 'Buyer',
      state: 'Red Sea',
      city: 'Port Sudan',
      address: 'Main street',
      commercialRegNo: 'CR-55',
      taxNo: 'TX-9',
      classId: await id(LookupTypes.customerClass, 'A'),
      typeId: await id(LookupTypes.customerType, 'COMPANY'),
      statusId: await id(LookupTypes.customerStatus, 'ACTIVE'),
      productIds: [gensets, solar],
      categoryId: gensets,
      creditLimit: 5000000,
      creditCurrency: 'SDG',
      paymentTerms: '30 days',
    ));
    expect(c.code, 'C-0001');
    expect(c.dateAdded, isNotNull);
    expect(c.nameAlt, 'البحر الأحمر للتجارة');
    expect(c.productIds, '$gensets,$solar');
    expect(c.creditLimit, 5000000);
    expect(c.paymentTerms, '30 days');
    expect(splitIds(c.productIds), [gensets, solar]);

    // Search finds the other-language name and the WhatsApp number.
    Future<int> hits(String q) async =>
        (await repo.list(CustomerFilter(search: q))).length;
    expect(await hits('البحر'), 1);
    expect(await hits('0912000003'), 1);
    expect(await hits('omar'), 1);
  });

  test('filters and counts by status, class, type and product', () async {
    final a = await id(LookupTypes.customerClass, 'A');
    final b = await id(LookupTypes.customerClass, 'B');
    final lead = await id(LookupTypes.customerStatus, 'LEAD');
    final active = await id(LookupTypes.customerStatus, 'ACTIVE');
    final dealer = await id(LookupTypes.customerType, 'DEALER');
    final solar = await id(LookupTypes.category, 'SOLAR');
    final tractors = await id(LookupTypes.category, 'TRACTORS');

    await repo.create(CustomerDraft(
        name: 'One', classId: a, statusId: lead, productIds: [solar]));
    await repo.create(CustomerDraft(
        name: 'Two',
        classId: a,
        statusId: active,
        typeId: dealer,
        productIds: [solar, tractors]));
    await repo.create(CustomerDraft(name: 'Three', classId: b));

    Future<List<String>> names(CustomerFilter f) async =>
        (await repo.list(f)).map((e) => e.customer.name).toList();
    expect(await names(CustomerFilter(classIds: {a})), ['One', 'Two']);
    expect(await names(CustomerFilter(statusIds: {lead})), ['One']);
    expect(await names(CustomerFilter(typeIds: {dealer})), ['Two']);
    expect(await names(CustomerFilter(productIds: {tractors})), ['Two']);
    expect(await names(CustomerFilter(productIds: {solar}, classIds: {a})),
        ['One', 'Two']);

    final counts = await repo.watchClassificationCounts().first;
    expect(counts.total, 3);
    expect(counts.byClass[a], 2);
    expect(counts.byClass[b], 1);
    expect(counts.byStatus[lead], 1);
    expect(counts.byStatus[null], 1);
  });

  test('duplicate warning checks phone, second phone and WhatsApp', () async {
    final first = await repo.create(const CustomerDraft(
        name: 'First', phone: '+249912000001', phone2: '+249912000002'));
    expect(
        (await repo.findDuplicateAnyPhone(['+249912000002']))?.id, first.id);
    expect(await repo.findDuplicateAnyPhone(['+249999999999']), isNull);
    expect(
        await repo.findDuplicateAnyPhone(['+249912000001'],
            excludeId: first.id),
        isNull);
  });

  test('list editor: add, rename, hide, reorder', () async {
    await lookups.add(LookupTypes.customerClass, en: 'VIP', ar: 'مميز');
    var all = await lookups.getByType(LookupTypes.customerClass,
        activeOnly: false);
    expect(all.map((e) => e.labelEn), ['Class A', 'Class B', 'Class C', 'VIP']);
    final vip = all.last;
    expect(vip.code, startsWith('CUSTOM_'));

    await lookups.rename(vip.id, en: 'Key account', ar: '');
    await lookups.setActive(all.first.id, false);
    await lookups.reorder([vip.id, ...all.take(3).map((e) => e.id)]);
    all = await lookups.getByType(LookupTypes.customerClass, activeOnly: false);
    expect(all.first.labelEn, 'Key account');
    expect(all.first.labelAr, 'Key account');
    final shown = await lookups.getByType(LookupTypes.customerClass);
    expect(shown.map((e) => e.labelEn), ['Key account', 'Class B', 'Class C']);
  });
}
