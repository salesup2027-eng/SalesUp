import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/core/ledger.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/ledger_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/features/export/workbook_export.dart';
import 'package:salesup/features/export/workbook_export_sheet.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late String c1;
  late String c2;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final customers = CustomersDao(db);
    c1 = (await customers.insert(
            const CustomerDraft(name: 'Port Sudan Power', phone: '+249912000001'),
            const CodeSettings()))
        .id;
    c2 = (await customers.insert(
            const CustomerDraft(name: 'Red Sea Farms', phone: '+249912000002'),
            const CodeSettings()))
        .id;
    final cheque =
        (await LookupsDao(db).getByCode(LookupTypes.paymentMethod, 'CHEQUE'))!;
    final dao = LedgerDao(db);
    await dao.insert(LedgerDraft(
        customerId: c1,
        kind: LedgerKind.invoice,
        entryDate: '2026-11-01',
        dueDate: '2026-11-10',
        reference: 'INV-7',
        amount: 3000000,
        currency: 'SDG'));
    await dao.insert(LedgerDraft(
        customerId: c1,
        kind: LedgerKind.payment,
        entryDate: '2026-12-05',
        amount: 1000000,
        currency: 'SDG',
        methodId: cheque.id,
        chequeNo: '000123',
        chequeDueDate: '2026-12-30'));
    await dao.insert(LedgerDraft(
        customerId: c2,
        kind: LedgerKind.invoice,
        entryDate: '2026-12-15',
        amount: 5000,
        currency: 'USD'));
  });
  tearDown(() => db.close());

  Future<WorkbookResult> build(WorkbookOptions o) async {
    final d = await loadWorkbookData(db, o);
    return buildWorkbook(WorkbookData(
      options: o,
      today: '2026-12-19',
      customers: d.customers,
      interactions: d.interactions,
      reminders: d.reminders,
      products: d.products,
      links: d.links,
      lookups: d.lookups,
      ledger: d.ledger,
    ));
  }

  List<String?> row(Sheet s, int r) =>
      s.row(r).map((c) => c?.value?.toString()).toList();
  int col(Sheet s, String header) =>
      s.row(0).indexWhere((c) => c?.value.toString() == header);

  test('Ledger sheet: debit / credit per currency, method, cheque', () async {
    final r = await build(const WorkbookOptions());
    final s = Excel.decodeBytes(r.bytes)['Ledger'];
    expect(r.rowCounts['Ledger'], 3);
    final inv = row(s, 1);
    expect(inv[0], 'L-0001');
    expect(s.row(1)[1]?.value, isA<DateCellValue>());
    expect(inv[col(s, 'Type')], 'Invoice');
    expect(inv[col(s, 'Debit (SDG)')], '3000000');
    expect(inv[col(s, 'Credit (SDG)')], isNull);
    final pay = row(s, 2);
    expect(pay[col(s, 'Credit (SDG)')], '1000000');
    expect(pay[col(s, 'Payment Method')], 'Cheque');
    expect(pay[col(s, 'Cheque No.')], '000123');
    expect(row(s, 3)[col(s, 'Debit (USD)')], '5000');
  });

  test('Balances sheet: one row per customer and currency, with aging',
      () async {
    final r = await build(const WorkbookOptions());
    final s = Excel.decodeBytes(r.bytes)['Balances'];
    expect(r.rowCounts['Balances'], 2);
    final b1 = row(s, 1);
    expect(b1.take(5), ['C-0001', 'Port Sudan Power', 'SDG', '2000000', '2000000']);
    expect(b1[col(s, '31–60 days late')], '2000000'); // due 11-10
    final b2 = row(s, 2);
    expect(b2.take(5), ['C-0002', 'Red Sea Farms', 'USD', '5000', '5000']);
    expect(b2[col(s, 'Not due yet')], '0'); // due 12-15, 4 days late
    expect(b2[col(s, '1–30 days late')], '5000');
  });

  test('period filters the Ledger rows but not the Balances', () async {
    final r = await build(
        const WorkbookOptions(from: '2026-12-01', to: '2026-12-31'));
    expect(r.rowCounts['Ledger'], 2);
    expect(r.rowCounts['Balances'], 2);
  });

  test('one customer, Arabic', () async {
    final r = await build(WorkbookOptions(customerId: c2, arabic: true));
    final book = Excel.decodeBytes(r.bytes);
    expect(book.tables.keys, containsAll(['دفتر الحسابات', 'الأرصدة']));
    expect(r.rowCounts['Ledger'], 1);
    expect(row(book['دفتر الحسابات'], 1)[4], 'فاتورة');
  });
}
