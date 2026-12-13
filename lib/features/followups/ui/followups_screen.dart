import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/periods.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../customers/ui/customer_tile.dart';
import '../providers/followups_providers.dart';

/// Follow-up queues from each customer's next follow-up date (read-only
/// until the follow-up log arrives in Phase 2).
class FollowUpsScreen extends ConsumerWidget {
  const FollowUpsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final bucket = ref.watch(followUpBucketProvider);
    final items = ref.watch(followUpListProvider(bucket));
    final today = ref.watch(todayProvider);

    final empty = switch (bucket) {
      FollowUpBucket.overdue => l.noOverdue,
      FollowUpBucket.today => l.noDueToday,
      FollowUpBucket.thisWeek => l.noDueThisWeek,
    };

    return Scaffold(
      appBar: AppBar(title: Text(l.navFollowUps)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, 0, Space.lg, Space.md),
            child: SegmentedButton<FollowUpBucket>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: FollowUpBucket.overdue,
                    label: Text(l.overdueLabel, maxLines: 1)),
                ButtonSegment(
                    value: FollowUpBucket.today,
                    label: Text(l.periodToday, maxLines: 1)),
                ButtonSegment(
                    value: FollowUpBucket.thisWeek,
                    label: Text(l.periodWeek, maxLines: 1)),
              ],
              selected: {bucket},
              onSelectionChanged: (s) =>
                  ref.read(followUpBucketProvider.notifier).set(s.first),
            ),
          ),
          Expanded(
            child: items.when(
              data: (list) => list.isEmpty
                  ? EmptyState(
                      icon: Icons.event_available_outlined,
                      message: empty,
                      actionLabel: l.viewCustomers,
                      onAction: () => context.go(Routes.customers),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: list.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, i) => CustomerTile(
                        item: list[i],
                        today: today,
                        onTap: () =>
                            context.push(Routes.customer(list[i].customer.id)),
                      ),
                    ),
              loading: () => const Padding(
                padding: EdgeInsets.all(Space.lg),
                child: Column(
                  children: [
                    SkeletonBox(),
                    SizedBox(height: Space.md),
                    SkeletonBox(),
                  ],
                ),
              ),
              error: (e, st) => Center(child: Text('$e')),
            ),
          ),
        ],
      ),
    );
  }
}
