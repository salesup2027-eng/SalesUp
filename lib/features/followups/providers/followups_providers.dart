import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../../core/periods.dart';
import '../../../data/daos/customers_dao.dart';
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

final followUpListProvider =
    StreamProvider.family<List<CustomerListItem>, FollowUpBucket>(
        (ref, bucket) {
  final todayStr = ref.watch(todayProvider);
  final settings = ref.watch(settingsProvider).value;
  final bounds = bucketBounds(
    bucket,
    parseIsoDate(todayStr),
    weekStartDay: settings?.weekStart ?? DateTime.saturday,
    weekLength: settings?.weekLength ?? 7,
  );
  return ref
      .watch(customerRepositoryProvider)
      .watchByFollowUp(from: bounds.from, to: bounds.to);
});
