import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/dates.dart';
import '../../../core/periods.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../data/providers.dart';

class FollowUpBucketNotifier extends Notifier<FollowUpBucket> {
  @override
  FollowUpBucket build() => FollowUpBucket.overdue;

  void set(FollowUpBucket bucket) => state = bucket;
}

/// Selected queue on the Follow-ups tab (Home's strip sets it too).
final followUpBucketProvider =
    NotifierProvider<FollowUpBucketNotifier, FollowUpBucket>(
        FollowUpBucketNotifier.new);

class InteractionFilterNotifier extends Notifier<InteractionFilter> {
  @override
  InteractionFilter build() => const InteractionFilter();

  void set(InteractionFilter f) => state = f;
  void setSearch(String q) => state = state.copyWith(search: q);
  void clear() => state = InteractionFilter(search: state.search);
}

/// Filters on the Follow-ups tab (date range, status, outcome, type,
/// overdue only).
final interactionFilterProvider =
    NotifierProvider<InteractionFilterNotifier, InteractionFilter>(
        InteractionFilterNotifier.new);

/// Next-follow-up bounds of [bucket] for the list query.
FollowUpQueueBounds queueBoundsFor(
  FollowUpBucket bucket,
  String todayIso, {
  int weekStartDay = DateTime.saturday,
  int weekLength = 7,
}) {
  if (bucket == FollowUpBucket.all) return const FollowUpQueueBounds();
  final b = bucketBounds(bucket, parseIsoDate(todayIso),
      weekStartDay: weekStartDay, weekLength: weekLength);
  return FollowUpQueueBounds(from: b.from, to: b.to, openOnly: true);
}

final followUpListProvider =
    StreamProvider.family<List<InteractionListItem>, FollowUpBucket>(
        (ref, bucket) {
  final today = ref.watch(todayProvider);
  final settings = ref.watch(settingsProvider).value;
  final filter = ref.watch(interactionFilterProvider);
  return ref.watch(interactionRepositoryProvider).watchList(
        filter,
        today: today,
        queue: queueBoundsFor(
          bucket,
          today,
          weekStartDay: settings?.weekStart ?? DateTime.saturday,
          weekLength: settings?.weekLength ?? 7,
        ),
      );
});

/// Counts on the queue chips.
final queueCountsProvider = StreamProvider<QueueCounts>((ref) {
  final today = ref.watch(todayProvider);
  final settings = ref.watch(settingsProvider).value;
  final week = weekRange(parseIsoDate(today),
      weekStartDay: settings?.weekStart ?? DateTime.saturday,
      length: settings?.weekLength ?? 7);
  return ref
      .watch(interactionRepositoryProvider)
      .watchQueueCounts(today: today, weekEnd: week.toIso);
});
