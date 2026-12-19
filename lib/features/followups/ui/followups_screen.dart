import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/periods.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/interactions_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/followups_providers.dart';
import 'interaction_filter_sheet.dart';
import 'interaction_form_screen.dart';
import 'interaction_tile.dart';
import 'lookup_label.dart';
import '../../export/workbook_export_sheet.dart';

/// Follow-up log (Excel Follow-Up Log; docs/03 screen 7): queues Overdue /
/// Today / This week / All, filters, quick status change.
class FollowUpsScreen extends ConsumerWidget {
  const FollowUpsScreen({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref, String route) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    final repo = ref.read(interactionRepositoryProvider);
    final result = await context.push<String>(route);
    if (result == followUpSavedResult) {
      messenger.showSnackBar(SnackBar(content: Text(l.followUpSaved)));
    } else if (result != null && result.startsWith(followUpDeletedPrefix)) {
      final id = result.substring(followUpDeletedPrefix.length);
      messenger.showSnackBar(SnackBar(
        content: Text(l.followUpDeleted),
        action: SnackBarAction(label: l.undo, onPressed: () => repo.restore(id)),
      ));
    }
  }

  Future<void> _changeStatus(
      BuildContext context, WidgetRef ref, InteractionListItem item) async {
    final l = AppLocalizations.of(context);
    final ar = isArabic(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(interactionRepositoryProvider);
    final statuses =
        await ref.read(lookupsDaoProvider).getByType(LookupTypes.status);
    if (!context.mounted) return;
    final picked = await showModalBottomSheet<Lookup>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              Space.lg, 0, Space.lg, Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.changeStatus, style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: Space.xs),
              Text(
                '${item.customerName} · #${item.interaction.logNo}',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: Space.lg),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final s in statuses)
                    ChoiceChip(
                      label: Text(lookupLabel(ctx, s)),
                      selected: s.id == item.interaction.statusId,
                      onSelected: (_) => Navigator.of(ctx).pop(s),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked.id == item.interaction.statusId) return;
    final previous = item.interaction.statusId;
    await repo.setStatus(item.interaction.id, picked.id);
    messenger.showSnackBar(SnackBar(
      content: Text(l.statusChangedTo(ar ? picked.labelAr : picked.labelEn)),
      action: SnackBarAction(
        label: l.undo,
        onPressed: () => repo.setStatus(item.interaction.id, previous),
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final bucket = ref.watch(followUpBucketProvider);
    final filter = ref.watch(interactionFilterProvider);
    final items = ref.watch(followUpListProvider(bucket));
    final counts = ref.watch(queueCountsProvider).value;
    final today = ref.watch(todayProvider);

    final empty = filter.isActive
        ? l.noFollowUpsMatch
        : switch (bucket) {
            FollowUpBucket.overdue => l.noOverdue,
            FollowUpBucket.today => l.noDueToday,
            FollowUpBucket.thisWeek => l.noDueThisWeek,
            FollowUpBucket.all => l.noFollowUpsYet,
          };

    String chipLabel(FollowUpBucket b) {
      final (String text, int? n) = switch (b) {
        FollowUpBucket.overdue => (l.overdueLabel, counts?.overdue),
        FollowUpBucket.today => (l.periodToday, counts?.today),
        FollowUpBucket.thisWeek => (l.periodWeek, counts?.thisWeek),
        FollowUpBucket.all => (l.all, null),
      };
      return n == null ? text : '$text ($n)';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.navFollowUps),
        actions: [
          IconButton(
            tooltip: l.exportToExcel,
            onPressed: () => showWorkbookExportSheet(context,
                period: ExportPeriod.month),
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: l.filters,
            onPressed: () async {
              final f = await showInteractionFilterSheet(context, filter);
              if (f != null) ref.read(interactionFilterProvider.notifier).set(f);
            },
            icon: Badge(
              isLabelVisible: filter.activeCount > 0,
              label: Text('${filter.activeCount}'),
              child: const Icon(Icons.tune),
            ),
          ),
          const SizedBox(width: Space.xs),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, 0, Space.lg, Space.sm),
            child: TextField(
              onChanged: ref.read(interactionFilterProvider.notifier).setSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.searchFollowUpsHint,
                isDense: true,
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Row(
              children: [
                for (final b in FollowUpBucket.values)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: Space.sm),
                    child: ChoiceChip(
                      label: Text(chipLabel(b)),
                      selected: bucket == b,
                      onSelected: (_) =>
                          ref.read(followUpBucketProvider.notifier).set(b),
                    ),
                  ),
                if (filter.activeCount > 0)
                  ActionChip(
                    avatar: const Icon(Icons.close, size: 18),
                    label: Text(l.clearFilters),
                    onPressed: ref.read(interactionFilterProvider.notifier).clear,
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.xs),
          Expanded(
            child: items.when(
              data: (list) => list.isEmpty
                  ? EmptyState(
                      icon: Icons.event_available_outlined,
                      message: empty,
                      actionLabel: l.newFollowUp,
                      onAction: () =>
                          _open(context, ref, Routes.newFollowUp()),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: list.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, i) => InteractionTile(
                        item: list[i],
                        today: today,
                        onTap: () => _open(context, ref,
                            Routes.followUp(list[i].interaction.id)),
                        onStatusTap: () => _changeStatus(context, ref, list[i]),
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
