import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/core/reminders.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/interactions_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/products_dao.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/export/workbook_export.dart';
import 'package:salesup/features/export/workbook_export_sheet.dart';
import 'package:salesup/features/export/xlsx_polish.dart';

const _today = '2026-12-17';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late Map<String, String> ids;

  Future<String> lookup(String type, String code) async =>
      (await LookupsDao(db).getByCode(type, code))!.id;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    ids = {};
    final cust = CustomersDao(db);
    Future<String> customer(String name, String phone, String status,
            String klass, String added, double credit, String cur) async =>
        (await cust.insert(
          CustomerDraft(
            name: name,
            phone: phone,
            statusId: await lookup(LookupTypes.customerStatus, status),
            classId: await lookup(LookupTypes.customerClass, klass),
            dateAdded: added,
            creditLimit: credit,
            creditCurrency: cur,
          ),
          const CodeSettings(),
        ))
            .id;
    ids['c1'] = await customer('Port Sudan Power', '+249912000001', 'LEAD',
        'A', '2026-12-01', 1000000, 'SDG');
    ids['c2'] = await customer('Red Sea Farms', '+249912000002', 'ACTIVE',
        'B', '2026-12-10', 5000, 'USD');
    ids['c3'] = await customer(
        'Old Client', '+249912000003', 'LOST', 'C', '2026-11-02', 0, 'SDG');

    final open = await lookup(LookupTypes.status, 'OPEN');
    final closed = await lookup(LookupTypes.status, 'CLOSED');
    final inter = InteractionsDao(db);
    Future<void> log(String c, String on, String status,
        {String? outcome, String? next}) async {
      await inter.insert(InteractionDraft(
        customerId: ids[c]!,
        occurredOn: on,
        statusId: status,
        outcomeId:
            outcome == null ? null : await lookup(LookupTypes.outcome, outcome),
        nextFollowUp: next,
        subject: 'Visit $on',
      ));
    }

    await log('c1', '2026-12-01', open,
        outcome: 'QUOTATION_SENT', next: '2026-12-05');
    await log('c1', '2026-12-08', closed, outcome: 'ORDER_CONFIRMED');
    await log('c2', '2026-12-10', open,
        outcome: 'COMPLAINT', next: '2026-12-20');
    await log('c3', '2026-11-05', open);

    final rem = RemindersDao(db);
    await rem.insert(ReminderDraft(
        kind: ReminderKind.payment,
        dueDate: '2026-12-20',
        dueTime: '09:00',
        customerId: ids['c1'],
        amount: 250000,
        currency: 'SDG'));
    await rem.insert(ReminderDraft(
        kind: ReminderKind.payment,
        dueDate: '2026-12-12',
        dueTime: '09:00',
        customerId: ids['c2'],
        amount: 1500,
        currency: 'USD'));
    await rem.insert(const ReminderDraft(
        kind: ReminderKind.meeting,
        dueDate: '2026-12-15',
        dueTime: '11:00',
        title: 'Team meeting'));
    await rem.insert(ReminderDraft(
        kind: ReminderKind.payment,
        dueDate: '2026-11-20',
        dueTime: '09:00',
        customerId: ids['c2'],
        amount: 200,
        currency: 'EUR'));

    final prod = ProductsDao(db);
    final p = await prod.insert(ProductDraft(
        name: 'Diesel genset 100 kVA',
        categoryId: await lookup(LookupTypes.category, 'GENSETS'),
        priceSdg: 45000000,
        priceUsd: 18000));
    await prod.addLink(
        customerId: ids['c1']!,
        productId: p.id,
        relation: ProductRelation.interest);
    await prod.addLink(
        customerId: ids['c2']!,
        productId: p.id,
        relation: ProductRelation.owned,
        qty: 2,
        serialNo: 'PK-9',
        purchaseDate: '2026-06-01');
  });
  tearDown(() => db.close());

  Future<WorkbookResult> build(WorkbookOptions o) async {
    final d = await loadWorkbookData(db, o);
    return buildWorkbook(WorkbookData(
      options: o,
      today: _today,
      customers: d.customers,
      interactions: d.interactions,
      reminders: d.reminders,
      products: d.products,
      links: d.links,
      lookups: d.lookups,
    ));
  }

  List<String?> row(Sheet s, int r) =>
      s.row(r).map((c) => c?.value?.toString()).toList();

  int col(Sheet s, String header) =>
      s.row(0).indexWhere((c) => c?.value.toString() == header);

  String sheetXml(WorkbookResult r, int n) => utf8.decode(readZip(r.bytes)
      .firstWhere((e) => e.name == 'xl/worksheets/sheet$n.xml')
      .data);

  test('all data, English: 11 sheets, headers, counts, types', () async {
    final r = await build(const WorkbookOptions());
    final book = Excel.decodeBytes(r.bytes);
    expect(book.tables.keys.toList(), [
      'Customers', 'Follow-Up Log', 'Reminders', 'Products',
      'Customer Products', 'Ledger', 'Balances', 'Daily Summary',
      'Weekly Summary', 'Monthly Summary', 'Lists',
    ]);
    expect(r.rowCounts['Customers'], 3);
    expect(r.rowCounts['Follow-Up Log'], 4);
    expect(r.rowCounts['Reminders'], 4);
    expect(r.rowCounts['Products'], 1);
    expect(r.rowCounts['Customer Products'], 2);
    expect(r.rowCounts['Monthly Summary'], 2); // Nov, Dec
    expect(r.rowCounts['Lists'], greaterThan(30));

    final customers = book['Customers'];
    expect(customers.maxRows, 4);
    expect(row(customers, 0).take(3), ['Customer ID', 'Customer Name', 'Phone']);
    final c1 = customers.row(1);
    expect(c1[1]?.value.toString(), 'Port Sudan Power');
    expect(c1[2]?.value, isA<TextCellValue>()); // phone stays text
    expect(c1[2]?.value.toString(), '+249912000001');
    expect(c1[col(customers, 'Date Added')]?.value, isA<DateCellValue>());
    expect(c1[col(customers, 'Credit Limit (SDG)')]?.value, isA<IntCellValue>());
    expect(c1[col(customers, 'Credit Limit (USD)')]?.value, isNull);
    expect(c1[col(customers, 'Status')]?.value.toString(), 'Prospect');
    expect(c1[col(customers, 'Interested in (products)')]?.value.toString(),
        'Diesel genset 100 kVA');
    final c2 = customers.row(2);
    expect(c2[col(customers, 'Credit Limit (USD)')]?.value.toString(), '5000');
    expect(c2[col(customers, 'Owns (products)')]?.value.toString(),
        'Diesel genset 100 kVA × 2');

    final log = book['Follow-Up Log'];
    expect(log.row(1)[1]?.value, isA<DateCellValue>());
    final overdue = col(log, 'Overdue');
    final yes = [for (var i = 1; i < log.maxRows; i++) log.row(i)[overdue]?.value?.toString()];
    expect(yes.where((v) => v == 'Yes'), hasLength(1)); // next 12-05, still open
  });

  test('reminders split SDG / USD / other currency', () async {
    final r = await build(const WorkbookOptions());
    final s = Excel.decodeBytes(r.bytes)['Reminders'];
    final sdg = col(s, 'Amount (SDG)');
    final usd = col(s, 'Amount (USD)');
    final other = col(s, 'Amount (other)');
    final cur = col(s, 'Other Currency');
    final rows = [for (var i = 1; i < s.maxRows; i++) row(s, i)];
    final eur = rows.firstWhere((x) => x[cur] == 'EUR');
    expect(eur[other], '200');
    expect(eur[sdg], isNull);
    expect(rows.firstWhere((x) => x[usd] == '1500')[sdg], isNull);
    expect(rows.any((x) => x[sdg] == '250000'), isTrue);
  });

  test('summaries follow the workbook report logic', () async {
    final r = await build(const WorkbookOptions(from: '2026-12-01', to: '2026-12-31'));
    final book = Excel.decodeBytes(r.bytes);
    final monthly = book['Monthly Summary'];
    expect(r.rowCounts['Monthly Summary'], 1);
    final m = row(monthly, 1);
    // contacts, contacted, new, due(open), quotes, orders, complaints, closed, rate
    expect(m.sublist(1), ['3', '2', '2', '2', '1', '1', '1', '1', '1']);
    final daily = book['Daily Summary'];
    final first = row(daily, 1);
    expect(daily.row(1)[0]?.value, isA<DateCellValue>());
    expect(first.sublist(1, 4), ['1', '1', '1']); // 12-01: 1 contact, 1 new
    final weekly = book['Weekly Summary'];
    expect(r.rowCounts['Weekly Summary'], greaterThanOrEqualTo(5));
    expect(weekly.row(1)[0]?.value, isA<DateCellValue>());
  });

  test('filters: status + date range', () async {
    final active = await lookup(LookupTypes.customerStatus, 'ACTIVE');
    final r = await build(WorkbookOptions(
        from: '2026-12-01', to: '2026-12-31', statusIds: {active}));
    expect(r.rowCounts['Customers'], 1);
    expect(r.rowCounts['Follow-Up Log'], 1);
    expect(r.rowCounts['Reminders'], 1); // no-customer meeting left out
    expect(r.rowCounts['Customer Products'], 1);
    expect(r.rowCounts['Products'], 1); // catalog is always whole
  });

  test('one customer, Arabic: Arabic sheets, right-to-left', () async {
    final r = await build(WorkbookOptions(customerId: ids['c1'], arabic: true));
    final book = Excel.decodeBytes(r.bytes);
    expect(book.tables.keys.first, 'العملاء');
    expect(book.tables.keys, contains('سجل المتابعة'));
    expect(row(book['العملاء'], 0).first, 'رقم العميل');
    expect(r.rowCounts['Customers'], 1);
    expect(r.rowCounts['Follow-Up Log'], 2);
    expect(row(book['العملاء'], 1)[col(book['العملاء'], 'الحالة')],
        'عميل محتمل');
    expect(sheetXml(r, 1), contains('rightToLeft="1"'));
  });

  test('frozen header and auto-filter on every sheet', () async {
    final r = await build(const WorkbookOptions());
    final xml = sheetXml(r, 1);
    expect(xml, contains('state="frozen"'));
    expect(xml, contains('<autoFilter ref="A1:AH4"/>'));
    expect(xml, isNot(contains('rightToLeft')));
    final wb = utf8.decode(
        readZip(r.bytes).firstWhere((e) => e.name == 'xl/workbook.xml').data);
    expect('_xlnm._FilterDatabase'.allMatches(wb), hasLength(11));
  });

  test('5,000 customers and 10,000 follow-ups build in time', () async {
    final d = await loadWorkbookData(db, const WorkbookOptions());
    final base = d.customers.first;
    final baseLog = d.interactions.first;
    final customers = [
      for (var i = 0; i < 5000; i++)
        CustomerListItem(
          customer: base.customer.copyWith(id: 'x$i', code: 'C-${10000 + i}'),
          totalContacts: 2,
        ),
    ];
    final logs = [
      for (var i = 0; i < 10000; i++)
        InteractionListItem(
          interaction: baseLog.interaction.copyWith(
              customerId: 'x${i % 5000}', logNo: 100 + i),
          customerName: 'Customer $i',
          customerCode: 'C-$i',
          statusCode: 'OPEN',
        ),
    ];
    final sw = Stopwatch()..start();
    final r = buildWorkbook(WorkbookData(
      options: const WorkbookOptions(),
      today: _today,
      customers: customers,
      interactions: logs,
      reminders: const [],
      products: d.products,
      links: const [],
      lookups: d.lookups,
    ));
    sw.stop();
    expect(r.rowCounts['Customers'], 5000);
    expect(Excel.decodeBytes(r.bytes)['Customers'].maxRows, 5001);
    // ignore: avoid_print
    print('5,000 customers: ${sw.elapsedMilliseconds} ms, ${r.bytes.length} bytes');
    expect(sw.elapsed.inSeconds, lessThan(60));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('file name and column letters', () {
    expect(workbookFileName(DateTime.utc(2026, 12, 17, 14, 5)),
        'SalesUp_Export_2026-12-17_1405.xlsx');
    expect([1, 26, 27, 34, 52, 53].map(columnLetters),
        ['A', 'Z', 'AA', 'AH', 'AZ', 'BA']);
  });

  test('zip write / read round trip keeps bytes', () {
    final entries = [
      ZipEntry('a.txt', Uint8List.fromList(utf8.encode('hello مرحبا'))),
      ZipEntry('dir/b.bin', Uint8List.fromList(List.generate(5000, (i) => i % 251))),
    ];
    final back = readZip(writeZip(entries));
    expect(back.map((e) => e.name), ['a.txt', 'dir/b.bin']);
    expect(utf8.decode(back.first.data), 'hello مرحبا');
    expect(back.last.data, entries.last.data);
    expect(crc32(utf8.encode('123456789')), 0xCBF43926);
  });

  test('background build works when called from a screen (phone share bug)',
      () async {
    final o = const WorkbookOptions();
    final d = await loadWorkbookData(db, o);
    final data = WorkbookData(
      options: o,
      today: _today,
      customers: d.customers,
      interactions: d.interactions,
      reminders: d.reminders,
      products: d.products,
      links: d.links,
      lookups: d.lookups,
    );
    final screen = _FakeScreen();
    try {
      final r = await screen.share(data, inline: false);
      expect(r.bytes, isNotEmpty);
      // The 0.8.0 code (Isolate.run inline next to a closure that uses
      // `this`) fails exactly like on the phone.
      await expectLater(screen.share(data, inline: true), throwsArgumentError);
    } finally {
      screen.port.close();
    }
  });
}

/// Stands in for the export sheet's State: it holds something that cannot
/// go to another isolate and uses `this` in a closure, like setState.
class _FakeScreen {
  final port = ReceivePort();
  bool busy = false;

  void _set(void Function() f) => f();

  Future<WorkbookResult> share(WorkbookData data, {required bool inline}) async {
    _set(() => busy = true);
    final r = inline
        ? await Isolate.run(() => buildWorkbook(data))
        : await buildWorkbookInBackground(data);
    _set(() => busy = false);
    return r;
  }
}
