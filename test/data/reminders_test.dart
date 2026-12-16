import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/reminders.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/data/daos/settings_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/repositories/customer_repository.dart';
import 'package:salesup/data/repositories/reminder_repository.dart';
import 'package:salesup/data/repositories/settings_repository.dart';

class FakeScheduler implements ReminderScheduler {
  final scheduled = <int>[];
  final cancelled = <int>[];
  int syncs = 0;

  @override
  Future<void> schedule(ReminderListItem item) async =>
      scheduled.add(item.reminder.seq);

  @override
  Future<void> cancel(int seq) async => cancelled.add(seq);

  @override
  Future<void> syncAll(List<ReminderListItem> open) async => syncs++;
}

void main() {
  late AppDatabase db;
  late ReminderRepository repo;
  late FakeScheduler scheduler;
  late Customer customer;
  final now = DateTime.utc(2026, 12, 15, 10, 0);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    scheduler = FakeScheduler();
    repo = ReminderRepository(RemindersDao(db), scheduler);
    final customers = CustomerRepository(
        CustomersDao(db), SettingsRepository(SettingsDao(db)));
    customer = await customers.create(const CustomerDraft(
        name: 'Port Sudan Gensets', phone: '+249912345678'));
  });

  tearDown(() => db.close());

  ReminderDraft draft(String date, String time,
          {ReminderKind kind = ReminderKind.payment,
          double? amount = 1000,
          String currency = 'SDG',
          RepeatRule repeat = RepeatRule.none}) =>
      ReminderDraft(
        kind: kind,
        dueDate: date,
        dueTime: time,
        customerId: customer.id,
        amount: amount,
        currency: currency,
        repeat: repeat,
      );

  test('create numbers reminders and schedules their alerts', () async {
    final a = await repo.create(draft('2026-12-20', '09:00'));
    final b = await repo.create(draft('2026-12-21', '09:00'));
    expect([a.seq, b.seq], [1, 2]);
    expect(scheduler.scheduled, [1, 2]);
    final item = await repo.getItem(a.id);
    expect(item!.customerName, 'Port Sudan Gensets');
    expect(item.customerPhone, '+249912345678');
    expect(item.reminder.alerts, '1440,60');
  });

  test('meeting keeps location, drops amount; payment keeps amount', () async {
    final m = await repo.create(const ReminderDraft(
        kind: ReminderKind.meeting,
        dueDate: '2026-12-20',
        dueTime: '11:00',
        location: 'BAMS office',
        amount: 99,
        title: 'Genset quote'));
    expect(m.location, 'BAMS office');
    expect(m.amount, isNull);
    final p = await repo.create(draft('2026-12-20', '11:00'));
    expect(p.amount, 1000);
    expect(p.location, isNull);
  });

  test('buckets and payment totals', () async {
    await repo.create(draft('2026-12-14', '09:00', amount: 300)); // overdue
    await repo.create(draft('2026-12-15', '09:30', amount: 200)); // overdue (earlier today)
    await repo.create(draft('2026-12-15', '15:00', amount: 100)); // today
    await repo.create(draft('2026-12-18', '09:00',
        amount: 50, currency: 'USD')); // upcoming
    await repo.create(draft('2026-12-19', '09:00',
        kind: ReminderKind.meeting, amount: null)); // upcoming meeting

    Future<int> count(ReminderBucket? b) async =>
        (await repo.list(ReminderFilter(bucket: b), now)).length;
    expect(await count(ReminderBucket.overdue), 2);
    expect(await count(ReminderBucket.today), 1);
    expect(await count(ReminderBucket.upcoming), 2);
    expect(await count(null), 5);

    final s = await repo.watchSummary(now).first;
    expect(s.overdue, 2);
    expect(s.today, 1);
    expect(s.upcoming, 2);
    expect(s.upcomingPayments, 2);
    expect(s.upcomingPaymentTotals, {'SDG': 100.0, 'USD': 50.0});
    expect(s.overduePayments, 2);
    expect(s.overduePaymentTotals, {'SDG': 500.0});

    final payments = await repo.list(
        const ReminderFilter(kind: ReminderKind.payment), now);
    expect(payments, hasLength(4));
    final search = await repo.list(const ReminderFilter(search: 'gensets'), now);
    expect(search, hasLength(5));
  });

  test('Done on a monthly reminder creates the next one; Undo removes it',
      () async {
    final r = await repo.create(
        draft('2026-01-31', '09:00', repeat: RepeatRule.monthly));
    final next = await repo.markDone(r.id);
    expect(next, isNotNull);
    expect(next!.dueDate, '2026-02-28');
    expect(next.parentId, r.id);
    expect((await repo.getItem(r.id))!.isDone, isTrue);
    expect(scheduler.cancelled, contains(r.seq));
    expect(scheduler.scheduled, contains(next.seq));

    // Done twice does nothing.
    expect(await repo.markDone(r.id), isNull);

    await repo.reopen(r.id, createdNextId: next.id);
    expect((await repo.getItem(r.id))!.isDone, isFalse);
    final open = await repo.list(const ReminderFilter(), now);
    expect(open.map((e) => e.reminder.id), [r.id]);
  });

  test('snooze, reschedule, delete and restore', () async {
    final r = await repo.create(draft('2026-12-14', '09:00'));
    await repo.snoozeUntil(r.id, DateTime.utc(2026, 12, 15, 12, 0));
    expect((await repo.getItem(r.id))!.reminder.snoozedUntil,
        '2026-12-15T12:00');

    await repo.reschedule(r.id, '2026-12-22', '10:30');
    final moved = (await repo.getItem(r.id))!.reminder;
    expect(moved.dueDate, '2026-12-22');
    expect(moved.dueTime, '10:30');
    expect(moved.snoozedUntil, isNull);

    scheduler.cancelled.clear();
    await repo.delete(r.id);
    expect(scheduler.cancelled, [r.seq]);
    expect(await repo.list(const ReminderFilter(), now), isEmpty);
    await repo.restore(r.id);
    expect(await repo.list(const ReminderFilter(), now), hasLength(1));
  });

  test('sync hands every open reminder to the scheduler', () async {
    await repo.create(draft('2026-12-20', '09:00'));
    await repo.syncNotifications();
    expect(scheduler.syncs, 1);
  });
}
