import '../../core/reminders.dart';
import '../daos/reminders_dao.dart';
import '../db/database.dart';

/// Puts a reminder's alerts on the phone (or takes them off). The real one
/// uses Android notifications; tests use [NoopReminderScheduler].
abstract class ReminderScheduler {
  /// Replaces every alert of [item] with its current ones.
  Future<void> schedule(ReminderListItem item);

  /// Removes every alert of reminder [seq].
  Future<void> cancel(int seq);

  /// Clears all alerts and schedules [open] again (app start).
  Future<void> syncAll(List<ReminderListItem> open);
}

class NoopReminderScheduler implements ReminderScheduler {
  const NoopReminderScheduler();

  @override
  Future<void> schedule(ReminderListItem item) async {}

  @override
  Future<void> cancel(int seq) async {}

  @override
  Future<void> syncAll(List<ReminderListItem> open) async {}
}

class ReminderRepository {
  ReminderRepository(this._dao, this._scheduler);
  final RemindersDao _dao;
  final ReminderScheduler _scheduler;

  Stream<List<ReminderListItem>> watchList(ReminderFilter f, DateTime now) =>
      _dao.watchList(f, now);

  Future<List<ReminderListItem>> list(ReminderFilter f, DateTime now) =>
      _dao.list(f, now).get();

  Stream<ReminderSummary> watchSummary(DateTime now,
          {String defaultCurrency = 'SDG'}) =>
      _dao.watchSummary(now, defaultCurrency: defaultCurrency);

  Future<ReminderListItem?> getItem(String id) => _dao.getItem(id);
  Future<ReminderListItem?> getItemBySeq(int seq) => _dao.getItemBySeq(seq);

  Future<void> _refresh(String id) async {
    final item = await _dao.getItem(id);
    if (item == null) return;
    if (item.isDone || item.reminder.deletedAt != null) {
      await _scheduler.cancel(item.reminder.seq);
    } else {
      await _scheduler.schedule(item);
    }
  }

  Future<Reminder> create(ReminderDraft d) async {
    final r = await _dao.insert(d);
    await _refresh(r.id);
    return r;
  }

  Future<void> update(String id, ReminderDraft d) async {
    await _dao.update(id, d);
    await _refresh(id);
  }

  /// Returns the next occurrence created for a repeating reminder.
  Future<Reminder?> markDone(String id) async {
    final next = await _dao.markDone(id);
    await _refresh(id);
    if (next != null) await _refresh(next.id);
    return next;
  }

  Future<void> reopen(String id, {String? createdNextId}) async {
    await _dao.reopen(id, createdNextId: createdNextId);
    await _refresh(id);
    if (createdNextId != null) await _refresh(createdNextId);
  }

  Future<void> snooze(String id, Duration by) async {
    await _dao.snooze(id, wallClockNow().add(by));
    await _refresh(id);
  }

  Future<void> snoozeUntil(String id, DateTime wallClockTime) async {
    await _dao.snooze(id, wallClockTime);
    await _refresh(id);
  }

  Future<void> reschedule(String id, String dueDate, String dueTime) async {
    await _dao.reschedule(id, dueDate, dueTime);
    await _refresh(id);
  }

  Future<void> delete(String id) async {
    await _dao.softDelete(id);
    await _refresh(id);
  }

  Future<void> restore(String id) async {
    await _dao.restore(id);
    await _refresh(id);
  }

  /// Re-creates every pending alert from the database.
  Future<void> syncNotifications() async =>
      _scheduler.syncAll(await _dao.openReminders());
}
