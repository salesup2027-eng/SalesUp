import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/products_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/core/customer_code.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late ProductsDao dao;
  late CustomersDao customers;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    dao = ProductsDao(db);
    customers = CustomersDao(db);
  });
  tearDown(() => db.close());

  Future<String> category(String code) async =>
      (await LookupsDao(db).getByCode(LookupTypes.category, code))!.id;

  Future<String> customer(String name, String phone) async =>
      (await customers.insert(
              CustomerDraft(name: name, phone: phone), const CodeSettings()))
          .id;

  test('new database: status list Prospect … Lost', () async {
    final s = await LookupsDao(db).getByType(LookupTypes.customerStatus);
    expect(s.map((x) => x.labelEn),
        ['Prospect', 'Closing deal', 'Regular customer', 'Inactive', 'Lost']);
    expect(s.map((x) => x.code),
        ['LEAD', 'CLOSING', 'ACTIVE', 'INACTIVE', 'LOST']);
  });

  test('codes P-0001 …, never reused after delete', () async {
    final a = await dao.insert(const ProductDraft(name: 'A'));
    final b = await dao.insert(const ProductDraft(name: 'B'));
    expect([a.code, b.code], ['P-0001', 'P-0002']);
    await dao.softDelete(b.id);
    final c = await dao.insert(const ProductDraft(name: 'C'));
    expect(c.code, 'P-0003');
    expect((await dao.list(const ProductFilter())).map((x) => x.product.name),
        ['A', 'C']);
  });

  test('search, category filter, hidden products', () async {
    final gen = await category('GENSETS');
    final solar = await category('SOLAR');
    await dao.insert(ProductDraft(
        name: 'Diesel genset 100 kVA',
        brand: 'Perkins',
        model: '1104C',
        categoryId: gen,
        priceSdg: 45000000,
        priceUsd: 18000));
    await dao.insert(ProductDraft(
        name: 'Solar panel 550 W', categoryId: solar, nameAlt: 'لوح شمسي'));
    await dao.insert(
        ProductDraft(name: 'Old genset', categoryId: gen, active: false));

    Future<List<String>> names(ProductFilter f) async =>
        (await dao.list(f)).map((x) => x.product.name).toList();

    expect(await names(const ProductFilter(search: 'perkins')),
        ['Diesel genset 100 kVA']);
    expect(await names(const ProductFilter(search: '1104')),
        ['Diesel genset 100 kVA']);
    expect(await names(const ProductFilter(search: 'شمسي')),
        ['Solar panel 550 W']);
    expect(await names(const ProductFilter(search: 'p-0002')),
        ['Solar panel 550 W']);
    expect(await names(const ProductFilter(search: '100%')), isEmpty);
    expect(await names(ProductFilter(categoryId: gen)),
        ['Diesel genset 100 kVA', 'Old genset']);
    expect(await names(ProductFilter(categoryId: gen, activeOnly: true)),
        ['Diesel genset 100 kVA']);
    final item = (await dao.list(const ProductFilter(search: 'perkins'))).single;
    expect(item.categoryEn, 'Gensets');
    expect(item.product.priceSdg, 45000000);
  });

  test('customer links: interest and owned, counts, edit, remove, undo',
      () async {
    final p = await dao.insert(const ProductDraft(name: 'Tractor 75 HP'));
    final c1 = await customer('Farmer One', '+249912000001');
    final c2 = await customer('Farmer Two', '+249912000002');
    final c3 = await customer('Farmer Three', '+249912000003');

    await dao.addLink(
        customerId: c1, productId: p.id, relation: ProductRelation.interest);
    final owned = await dao.addLink(
        customerId: c2,
        productId: p.id,
        relation: ProductRelation.owned,
        qty: 2,
        serialNo: ' TR-001 ',
        purchaseDate: '2026-01-15');
    await dao.addLink(
        customerId: c3, productId: p.id, relation: ProductRelation.owned);

    var item = (await dao.list(const ProductFilter())).single;
    expect(item.interestedCount, 1);
    expect(item.ownedCount, 3);

    final mine = await dao.watchForCustomer(c2).first;
    expect(mine.single.product.name, 'Tractor 75 HP');
    expect(mine.single.link.serialNo, 'TR-001');
    expect(mine.single.link.purchaseDate, '2026-01-15');

    final who = await dao.watchForProduct(p.id).first;
    expect(who.map((x) => x.customerName).toSet(),
        {'Farmer One', 'Farmer Two', 'Farmer Three'});

    await dao.updateLink(owned,
        relation: ProductRelation.owned, qty: 1, serialNo: 'TR-002');
    expect((await dao.getLink(owned))!.serialNo, 'TR-002');

    // A deleted customer is not counted.
    await customers.softDelete(c3);
    item = (await dao.list(const ProductFilter())).single;
    expect(item.ownedCount, 1);
    expect(await dao.watchForProduct(p.id).first, hasLength(2));

    await dao.removeLink(owned);
    expect(await dao.watchForCustomer(c2).first, isEmpty);
    await dao.restoreLink(owned);
    expect(await dao.watchForCustomer(c2).first, hasLength(1));
  });

  test('update keeps the code', () async {
    final p = await dao.insert(const ProductDraft(name: 'Filter'));
    await dao.update(
        p.id, const ProductDraft(name: 'Oil filter', priceUsd: 12.5, stockQty: 40));
    final x = (await dao.getById(p.id))!;
    expect(x.code, 'P-0001');
    expect(x.name, 'Oil filter');
    expect(x.priceUsd, 12.5);
    expect(x.stockQty, 40);
  });
}
