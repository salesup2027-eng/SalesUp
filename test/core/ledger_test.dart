import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/ledger.dart';
import 'package:salesup/features/backup/backup_reminder.dart';
import 'package:salesup/features/backup/ui/backup_banner.dart';

LedgerLine _l(LedgerKind k, double amount, String date,
        {String currency = 'SDG', String? due}) =>
    LedgerLine(
        kind: k, amount: amount, currency: currency, entryDate: date, dueDate: due);

void main() {
  const today = '2026-12-19';

  test('invoice minus payment; nothing overdue when paid in full', () {
    final b = computeBalances([
      _l(LedgerKind.invoice, 1000, '2026-12-01'),
      _l(LedgerKind.payment, 1000, '2026-12-05'),
    ], today: today);
    expect(b.single.balance, 0);
    expect(b.single.overdue, 0);
  });

  test('payments pay the oldest due date first (aging buckets)', () {
    final b = computeBalances([
      _l(LedgerKind.opening, 500, '2026-08-01'), // 140 days late
      _l(LedgerKind.invoice, 1000, '2026-10-01', due: '2026-10-31'), // 49
      _l(LedgerKind.invoice, 2000, '2026-12-10', due: '2027-01-10'), // not due
      _l(LedgerKind.payment, 700, '2026-12-15'),
    ], today: today).single;
    expect(b.balance, 2800);
    // 700 pays the 500 opening balance and 200 of the October invoice.
    expect(b.aging[AgingBucket.over90], 0);
    expect(b.aging[AgingBucket.d31to60], 800);
    expect(b.aging[AgingBucket.notDue], 2000);
    expect(b.overdue, 800);
  });

  test('due today is not late; one day after is 1–30', () {
    final b = computeBalances([
      _l(LedgerKind.invoice, 100, '2026-12-19'),
      _l(LedgerKind.invoice, 50, '2026-12-18'),
    ], today: today).single;
    expect(b.aging[AgingBucket.notDue], 100);
    expect(b.aging[AgingBucket.d1to30], 50);
  });

  test('currencies are never mixed; SDG then USD then others', () {
    final b = computeBalances([
      _l(LedgerKind.invoice, 200, '2026-12-01', currency: 'EUR'),
      _l(LedgerKind.invoice, 5000, '2026-12-01', currency: 'USD'),
      _l(LedgerKind.invoice, 3000000, '2026-12-01'),
      _l(LedgerKind.payment, 1000, '2026-12-02', currency: 'USD'),
    ], today: today);
    expect(b.map((x) => x.currency), ['SDG', 'USD', 'EUR']);
    expect(b.map((x) => x.balance), [3000000, 4000, 200]);
  });

  test('overpayment leaves the customer with credit', () {
    final b = computeBalances([
      _l(LedgerKind.invoice, 100, '2026-12-01'),
      _l(LedgerKind.payment, 150, '2026-12-02'),
      _l(LedgerKind.creditNote, 10, '2026-12-03'),
    ], today: today).single;
    expect(b.balance, -60);
    expect(b.overdue, 0);
  });

  test('a back-dated payment counts the same', () {
    final b = computeBalances([
      _l(LedgerKind.payment, 400, '2026-11-01'),
      _l(LedgerKind.invoice, 1000, '2026-11-15'),
    ], today: today).single;
    expect(b.balance, 600);
    expect(b.aging[AgingBucket.d31to60], 600); // due 11-15, 34 days late
  });

  test('receivable totals and approximate SDG', () {
    final t = sumReceivables([
      computeBalances([_l(LedgerKind.invoice, 100, '2026-12-01')], today: today),
      computeBalances([
        _l(LedgerKind.invoice, 10, '2026-12-25', currency: 'USD'),
        _l(LedgerKind.invoice, 50, '2026-12-01'),
        _l(LedgerKind.payment, 80, '2026-12-02'),
      ], today: today),
      computeBalances([
        _l(LedgerKind.invoice, 5, '2026-12-01'),
        _l(LedgerKind.payment, 5, '2026-12-01'),
      ], today: today),
    ]);
    expect(t.owed, {'SDG': 100, 'USD': 10});
    expect(t.overdue, {'SDG': 100});
    expect(t.customersOwing, 2);
    expect(approxSdg(t.owed, 2500), 25100);
  });

  test('weekly backup reminder: next Thursday 18:00 after now', () {
    // 2026-12-19 is a Saturday.
    expect(nextWeekly(DateTime.utc(2026, 12, 19, 10), DateTime.thursday, '18:00'),
        DateTime.utc(2026, 12, 24, 18));
    // On Thursday before the time: today; after: next week.
    expect(nextWeekly(DateTime.utc(2026, 12, 24, 17), DateTime.thursday, '18:00'),
        DateTime.utc(2026, 12, 24, 18));
    expect(nextWeekly(DateTime.utc(2026, 12, 24, 18), DateTime.thursday, '18:00'),
        DateTime.utc(2026, 12, 31, 18));
  });

  test('days since last backup', () {
    final now = DateTime.utc(2026, 12, 19, 12);
    expect(daysSinceBackup(null, now), isNull);
    expect(daysSinceBackup(DateTime.utc(2026, 12, 12, 11), now), 7);
    expect(daysSinceBackup(DateTime.utc(2026, 12, 19, 8), now), 0);
  });
}
