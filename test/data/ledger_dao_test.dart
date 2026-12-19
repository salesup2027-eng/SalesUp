import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/core/ledger.dart';
import 'package:salesup/core/reminders.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/ledger_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/data/db/database.dart';

void main() {
  late AppDatabase db;
  late LedgerDao dao;
  late String c1;
  late String c2;
  const today = '2026-12-19';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dao = LedgerDao(db);
    final customers = CustomersDao(db);
    c1 = (await customers.insert(
            const CustomerDraft(name: 'Port Sudan Power', phone: '+249912000001'),
            const CodeSettings()))
        .id;
    c2 = (await customers.insert(
            const CustomerDraft(name: 'Red Sea Farms', phone: '+249912000002'),
            const CodeSettings()))
        .id;
  });
  tearDown(() => db.close());

  LedgerDraft draft(String customer, LedgerKind kind, double amount,
          {String currency = 'SDG', String date = '2026-12-01', String? due}) =>
      LedgerDraft(
          customerId: customer,
          kind: kind,
          entryDate: date,
          amount: amount,
          currency: currency,
          dueDate: due);

  test('L-numbers, balances, delete and undo', () async {
    final a = await dao.insert(draft(c1, LedgerKind.invoice, 1000));
    final b = await dao.insert(draft(c1, LedgerKind.payment, 300));
    expect([a.code, b.code], ['L-0001', 'L-0002']);
    var bal = await dao.watchCustomerBalances(c1, today: today).first;
    expect(bal.single.balance, 700);
    expect(bal.single.overdue, 700);

    await dao.softDelete(b.id);
    bal = await dao.watchCustomerBalances(c1, today: today).first;
    expect(bal.single.balance, 1000);
    expect(await dao.watchForCustomer(c1).first, hasLength(1));

    await dao.restore(b.id);
    bal = await dao.watchCustomerBalances(c1, today: today).first;
    expect(bal.single.balance, 700);
  });

  test('payment fields: method kept, due date dropped; zero refused', () async {
    final bankak =
        (await LookupsDao(db).getByCode(LookupTypes.paymentMethod, 'BANKAK'))!;
    final e = await dao.insert(LedgerDraft(
        customerId: c1,
        kind: LedgerKind.payment,
        entryDate: '2026-12-02',
        amount: 50,
        currency: 'SDG',
        methodId: bankak.id,
        dueDate: '2027-01-01'));
    expect(e.methodId, bankak.id);
    expect(e.dueDate, isNull);
    final item = (await dao.watchForCustomer(c1).first).single;
    expect(item.methodEn, 'Bankak');
    expect(item.methodAr, 'بنكك');
    expect(() => dao.insert(draft(c1, LedgerKind.invoice, 0)),
        throwsArgumentError);
  });

  test('receivables leave out deleted customers', () async {
    await dao.insert(draft(c1, LedgerKind.invoice, 1000));
    await dao.insert(draft(c2, LedgerKind.invoice, 50, currency: 'USD'));
    var t = await dao.watchReceivables(today: today).first;
    expect(t.owed, {'SDG': 1000, 'USD': 50});
    expect(t.customersOwing, 2);
    await CustomersDao(db).softDelete(c2);
    t = await dao.watchReceivables(today: today).first;
    expect(t.owed, {'SDG': 1000});
    final rows = await dao.allBalances(today: today);
    expect(rows.map((r) => r.customerName), ['Port Sudan Power']);
  });

  test('exchange rate: newest date is current; delete and undo', () async {
    expect(await dao.currentRate(), isNull);
    await dao.addRate('2026-12-01', 2400);
    await dao.addRate('2026-12-15', 2550);
    await dao.addRate('2026-12-10', 2500);
    expect((await dao.currentRate())!.sdgPerUsd, 2550);
    final current = (await dao.watchCurrentRate().first)!;
    await dao.deleteRate(current.id);
    expect((await dao.currentRate())!.sdgPerUsd, 2500);
    await dao.restoreRate(current.id);
    expect((await dao.watchRates().first).map((r) => r.sdgPerUsd),
        [2550, 2500, 2400]);
    expect(() => dao.addRate('2026-12-16', 0), throwsArgumentError);
  });

  test('a payment reminder links to its ledger payment', () async {
    final reminders = RemindersDao(db);
    final r = await reminders.insert(ReminderDraft(
        kind: ReminderKind.payment,
        dueDate: '2026-12-20',
        dueTime: '09:00',
        customerId: c1,
        amount: 250000,
        currency: 'SDG'));
    final e = await dao.insert(draft(c1, LedgerKind.payment, 250000));
    await reminders.setLedgerEntry(r.id, e.id);
    await reminders.markDone(r.id);
    final after = (await reminders.getById(r.id))!;
    expect(after.ledgerEntryId, e.id);
    expect(after.status, ReminderStatus.done);
  });
}
