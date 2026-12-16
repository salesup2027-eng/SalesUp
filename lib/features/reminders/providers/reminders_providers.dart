import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/reminders.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../data/providers.dart';

class ReminderFilterNotifier extends Notifier<ReminderFilter> {
  @override
  ReminderFilter build() => const ReminderFilter();

  void setBucket(ReminderBucket? bucket) =>
      state = state.copyWith(bucket: () => bucket);

  void setKind(ReminderKind? kind) => state = state.copyWith(kind: () => kind);
}

final reminderFilterProvider =
    NotifierProvider<ReminderFilterNotifier, ReminderFilter>(
        ReminderFilterNotifier.new);

DateTime _now(Ref ref) =>
    ref.watch(minuteClockProvider).value ?? wallClockNow();

final remindersListProvider = StreamProvider<List<ReminderListItem>>((ref) {
  final filter = ref.watch(reminderFilterProvider);
  return ref.watch(reminderRepositoryProvider).watchList(filter, _now(ref));
});

final reminderSummaryProvider = StreamProvider<ReminderSummary>((ref) {
  final currency = ref.watch(settingsProvider).value?.defaultCurrency ?? 'SDG';
  return ref
      .watch(reminderRepositoryProvider)
      .watchSummary(_now(ref), defaultCurrency: currency);
});

/// The next few open reminders (Home).
final nextRemindersProvider = StreamProvider<List<ReminderListItem>>((ref) =>
    ref
        .watch(reminderRepositoryProvider)
        .watchList(const ReminderFilter(), _now(ref))
        .map((list) => list.take(3).toList()));
