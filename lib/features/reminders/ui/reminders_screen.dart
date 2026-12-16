import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/reminders.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/reminders_dao.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../export/excel_export.dart';
import '../../export/export_sheet.dart';
import '../notifications/reminder_text.dart';
import '../providers/reminders_providers.dart';
import 'reminder_tile.dart';

/// Reminders: chips Overdue / Today / Upcoming / Done (+ all open), type
/// filter, list with Done / Snooze / Reschedule / Call / WhatsApp.
class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final filter = ref.read(reminderFilterProvider);
    final now = ref.read(minuteClockProvider).value ?? wallClockNow();
    final items =
        await ref.read(reminderRepositoryProvider).list(filter, now);
    if (!context.mounted) return;
    await showExportSheet(
      context,
      title: l.exportReminders,
      summary: l.exportRemindersSummary(items.length),
      fileName: exportFileName('Reminders', ref.read(todayProvider)),
      build: (arabic) async => buildRemindersXlsx(items, arabic: arabic),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final filter = ref.watch(reminderFilterProvider);
    final notifier = ref.read(reminderFilterProvider.notifier);
    final items = ref.watch(remindersListProvider);
    final summary = ref.watch(reminderSummaryProvider).value;
    final now = ref.watch(minuteClockProvider).value ?? wallClockNow();

    String withCount(String label, int? n) =>
        n == null ? label : '$label · $n';

    final buckets = <(ReminderBucket?, String)>[
      (null, withCount(l.allOpen,
          summary == null ? null : summary.overdue + summary.today + summary.upcoming)),
      (ReminderBucket.overdue, withCount(l.overdueLabel, summary?.overdue)),
      (ReminderBucket.today, withCount(l.periodToday, summary?.today)),
      (ReminderBucket.upcoming, withCount(l.upcoming, summary?.upcoming)),
      (ReminderBucket.done, l.doneLabel),
    ];
    final kinds = <(ReminderKind?, String)>[
      (null, l.allTypes),
      for (final k in ReminderKind.values) (k, reminderKindLabel(l, k)),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l.reminders),
        actions: [
          IconButton(
            tooltip: l.exportToExcel,
            icon: const Icon(Icons.ios_share),
            onPressed: () => _export(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.newReminder()),
        icon: const Icon(Icons.alarm_add),
        label: Text(l.newReminder),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg, vertical: Space.sm),
              children: [
                for (final (b, label) in buckets)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: Space.sm),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: filter.bucket == b,
                      onSelected: (_) => notifier.setBucket(b),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.lg),
              children: [
                for (final (k, label) in kinds)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: Space.sm),
                    child: FilterChip(
                      avatar: k == null
                          ? null
                          : Icon(reminderKindIcon(k), size: 18),
                      label: Text(label),
                      selected: filter.kind == k,
                      onSelected: (_) => notifier.setKind(k),
                    ),
                  ),
              ],
            ),
          ),
          if (summary != null &&
              (filter.kind == null || filter.kind == ReminderKind.payment) &&
              summary.upcomingPayments + summary.overduePayments > 0)
            _PaymentTotalsBar(summary: summary),
          const Divider(height: 1),
          Expanded(
            child: items.when(
              data: (list) => list.isEmpty
                  ? EmptyState(
                      icon: Icons.alarm_outlined,
                      message: l.noReminders,
                      actionLabel: l.newReminder,
                      onAction: () => context.push(Routes.newReminder()),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: list.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, i) => ReminderTile(
                        item: list[i],
                        now: now,
                        onTap: () => context
                            .push(Routes.reminder(list[i].reminder.id)),
                      ),
                    ),
              loading: () => const Padding(
                padding: EdgeInsets.all(Space.lg),
                child: Column(children: [
                  SkeletonBox(),
                  SizedBox(height: Space.md),
                  SkeletonBox(),
                ]),
              ),
              error: (e, st) => Center(child: Text('$e')),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentTotalsBar extends StatelessWidget {
  const _PaymentTotalsBar({required this.summary});

  final ReminderSummary summary;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.lg, 0, Space.lg, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (summary.upcomingPayments > 0)
            Text(
              l.paymentsUpcomingTotal(summary.upcomingPayments,
                  formatTotals(summary.upcomingPaymentTotals)),
              style: tabular(theme.textTheme.bodyMedium),
            ),
          if (summary.overduePayments > 0)
            Text(
              l.paymentsOverdueTotal(summary.overduePayments,
                  formatTotals(summary.overduePaymentTotals)),
              style: tabular(theme.textTheme.bodyMedium)
                  .copyWith(color: theme.colorScheme.error),
            ),
        ],
      ),
    );
  }
}
