import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/brand_mark.dart';
import '../../../core/clock.dart';
import '../../../core/periods.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../customers/providers/customers_providers.dart';
import '../../customers/ui/customer_tile.dart';
import '../../followups/providers/followups_providers.dart';
import '../../reminders/notifications/reminder_text.dart';
import '../../reminders/providers/reminders_providers.dart';
import '../../reminders/ui/reminder_tile.dart';
import '../../../core/reminders.dart';
import '../../../data/daos/reminders_dao.dart';
import '../providers/home_providers.dart';
import '../../backup/ui/backup_banner.dart';
import '../../ledger/providers/ledger_providers.dart';
import '../../ledger/ui/approx_sdg.dart';

String periodLabel(AppLocalizations l, Period p) => switch (p) {
      Period.today => l.periodToday,
      Period.week => l.periodWeek,
      Period.month => l.periodMonth,
    };

/// Home dashboard: summary card, follow-up strip, up next, shortcut tiles.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  void _openFollowUps(
      BuildContext context, WidgetRef ref, FollowUpBucket bucket) {
    ref.read(followUpBucketProvider.notifier).set(bucket);
    context.go(Routes.followUps);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final userName = ref.watch(settingsProvider).value?.userName ?? '';
    final counts = ref.watch(dashboardProvider);
    final upNext = ref.watch(upNextProvider);
    final today = ref.watch(todayProvider);
    final c = counts.value;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Space.lg,
        title: Row(
          children: [
            const SalesUpMark(size: 28),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: l.wordmarkStart),
                  TextSpan(
                    text: l.wordmarkEnd,
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ]),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l.settings,
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
          const SizedBox(width: Space.xs),
        ],
      ),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.lg, Space.xs, Space.lg, 96),
        children: [
          Text(
            userName.isEmpty ? l.greetingNoName : l.greeting(userName),
            style: theme.textTheme.titleMedium,
          ),
          Text(
            DateFormat.yMMMMEEEEd(locale).format(khartoumNow()),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const BackupBanner(),
          const SizedBox(height: Space.lg),
          if (c == null)
            const SkeletonBox(height: 176)
          else
            _HeroCard(counts: c),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Expanded(
                child: _CountChip(
                  label: l.overdueLabel,
                  count: c?.overdue,
                  kind: _ChipKind.danger,
                  onTap: () =>
                      _openFollowUps(context, ref, FollowUpBucket.overdue),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _CountChip(
                  label: l.periodToday,
                  count: c?.dueToday,
                  kind: _ChipKind.brand,
                  onTap: () =>
                      _openFollowUps(context, ref, FollowUpBucket.today),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: _CountChip(
                  label: l.periodWeek,
                  count: c?.thisWeek,
                  kind: _ChipKind.neutral,
                  onTap: () =>
                      _openFollowUps(context, ref, FollowUpBucket.thisWeek),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          const _RemindersCard(),
          const SizedBox(height: Space.md),
          const _ReceivablesCard(),
          const SizedBox(height: Space.md),
          _UpNextCard(
            items: upNext.value,
            today: today,
            onSeeAll: () {
              ref
                  .read(customerFilterProvider.notifier)
                  .setSort(CustomerSort.overdueFirst);
              context.go(Routes.customers);
            },
          ),
          const SizedBox(height: Space.md),
          _TileRow(children: [
            _ShortcutTile(
              icon: Icons.groups_outlined,
              title: l.customers,
              subtitle: l.customersCount(c?.totalCustomers ?? 0),
              onTap: () => context.go(Routes.customers),
            ),
            _ShortcutTile(
              icon: Icons.event_repeat_outlined,
              title: l.navFollowUps,
              subtitle: l.followUpsWeekCount(c?.thisWeek ?? 0),
              onTap: () => context.go(Routes.followUps),
            ),
          ]),
          const SizedBox(height: Space.md),
          _TileRow(children: [
            _ShortcutTile(
              icon: Icons.bar_chart_outlined,
              title: l.navReports,
              subtitle: l.tileReportsSub,
              onTap: () => context.go(Routes.reports),
            ),
            _ShortcutTile(
              icon: Icons.tune,
              title: l.settings,
              subtitle: l.tileSettingsSub,
              onTap: () => context.push(Routes.settings),
            ),
          ]),
        ],
      ),
    );
  }
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({required this.counts});

  final DashboardCounts counts;

  Future<void> _pickPeriod(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final current = ref.read(periodProvider);
    final picked = await showModalBottomSheet<Period>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.lg, 0, Space.lg, Space.sm),
              child: Text(l.choosePeriod,
                  style: Theme.of(ctx).textTheme.titleLarge),
            ),
            for (final p in Period.values)
              ListTile(
                minTileHeight: 56,
                title: Text(periodLabel(l, p)),
                trailing: p == current
                    ? Icon(Icons.check,
                        color: Theme.of(ctx).colorScheme.primary)
                    : null,
                onTap: () => Navigator.of(ctx).pop(p),
              ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (picked != null) ref.read(periodProvider.notifier).set(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final period = ref.watch(periodProvider);
    final soft = onHero.withValues(alpha: 0.82);

    return Container(
      decoration: const BoxDecoration(
        gradient: heroGradient,
        borderRadius: Radii.cardAll,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const PositionedDirectional(
            end: -28,
            bottom: -28,
            child: ExcludeSemantics(
              child: Opacity(
                opacity: 0.12,
                child: SalesUpMark(size: 150, reversed: true),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.followUpsDue,
                        style: text.titleSmall?.copyWith(color: soft),
                      ),
                    ),
                    Material(
                      color: onHero.withValues(alpha: 0.16),
                      shape: const StadiumBorder(),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => _pickPeriod(context, ref),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                                Space.md, Space.xs, Space.sm, Space.xs),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(periodLabel(l, period),
                                    style: text.labelLarge
                                        ?.copyWith(color: onHero)),
                                const Icon(Icons.expand_more,
                                    color: onHero, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(
                  '${counts.dueInPeriod}',
                  style: tabular(text.displayMedium).copyWith(
                    color: onHero,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  children: [
                    _HeroPill(
                      label: l.newCustomers,
                      value: counts.newInPeriod,
                    ),
                    _HeroPill(
                      label: l.overdueLabel,
                      value: counts.overdue,
                      danger: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label, required this.value, this.danger = false});

  final String label;
  final int value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Danger pill: brand danger text on a white pill (readable on green).
    final bg = danger ? Colors.white : onHero.withValues(alpha: 0.16);
    final fg = danger ? Brand.danger : onHero;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: Radii.controlAll,
      ),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(
            text: '$value ',
            style: tabular(text.labelLarge)
                .copyWith(color: fg, fontWeight: FontWeight.w700),
          ),
          TextSpan(text: label, style: text.labelMedium?.copyWith(color: fg)),
        ]),
        semanticsLabel: '$label $value',
      ),
    );
  }
}

enum _ChipKind { danger, brand, neutral }

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.label,
    required this.count,
    required this.kind,
    required this.onTap,
  });

  final String label;
  final int? count;
  final _ChipKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (Color bg, Color fg, BorderSide side) = switch (kind) {
      _ChipKind.danger => (dangerTint(scheme), scheme.error, BorderSide.none),
      _ChipKind.brand => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          BorderSide.none
        ),
      _ChipKind.neutral => (
          scheme.surfaceContainerLowest,
          scheme.onSurface,
          BorderSide(color: scheme.outlineVariant)
        ),
    };
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(borderRadius: Radii.controlAll, side: side),
      child: InkWell(
        borderRadius: Radii.controlAll,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: Space.sm, vertical: Space.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  count == null ? '–' : '$count',
                  style: tabular(theme.textTheme.titleLarge)
                      .copyWith(color: fg, fontWeight: FontWeight.w700),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UpNextCard extends StatelessWidget {
  const _UpNextCard({
    required this.items,
    required this.today,
    required this.onSeeAll,
  });

  final List<CustomerListItem>? items;
  final String today;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final list = items;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, Space.sm, Space.xs, 0),
            child: Row(
              children: [
                Expanded(
                    child: Text(l.upNext, style: theme.textTheme.titleMedium)),
                TextButton(onPressed: onSeeAll, child: Text(l.seeAll)),
              ],
            ),
          ),
          if (list == null)
            const Padding(
              padding: EdgeInsets.all(Space.lg),
              child: SkeletonBox(height: 56, radius: Radii.control),
            )
          else if (list.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.lg, 0, Space.lg, Space.lg),
              child: Text(
                l.noUpcoming,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            for (final item in list)
              CustomerTile(
                item: item,
                today: today,
                onTap: () => context.push(Routes.customer(item.customer.id)),
              ),
        ],
      ),
    );
  }
}

/// Two equal-height tiles side by side.
class _TileRow extends StatelessWidget {
  const _TileRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: children[0]),
          const SizedBox(width: Space.md),
          Expanded(child: children[1]),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 112),
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MintIconTile(icon: icon),
                const SizedBox(height: Space.md),
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reminders on Home: overdue, today, upcoming payments with totals, and
/// the next three reminders.
class _RemindersCard extends ConsumerWidget {
  const _RemindersCard();

  void _open(BuildContext context, WidgetRef ref, ReminderBucket? bucket,
      {ReminderKind? kind}) {
    final n = ref.read(reminderFilterProvider.notifier);
    n.setBucket(bucket);
    n.setKind(kind);
    context.push(Routes.reminders);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final summary = ref.watch(reminderSummaryProvider).value;
    final next = ref.watch(nextRemindersProvider).value;
    final now = ref.watch(minuteClockProvider).value ?? wallClockNow();
    final s = summary ?? const ReminderSummary();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, Space.sm, Space.xs, 0),
            child: Row(
              children: [
                Expanded(
                    child: Text(l.reminders,
                        style: theme.textTheme.titleMedium)),
                IconButton(
                  tooltip: l.newReminder,
                  icon: const Icon(Icons.alarm_add),
                  onPressed: () => context.push(Routes.newReminder()),
                ),
                TextButton(
                  onPressed: () => _open(context, ref, null),
                  child: Text(l.seeAll),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: Row(
              children: [
                Expanded(
                  child: _CountChip(
                    label: l.overdueLabel,
                    count: summary?.overdue,
                    kind: _ChipKind.danger,
                    onTap: () =>
                        _open(context, ref, ReminderBucket.overdue),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: _CountChip(
                    label: l.periodToday,
                    count: summary?.today,
                    kind: _ChipKind.brand,
                    onTap: () => _open(context, ref, ReminderBucket.today),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: _CountChip(
                    label: l.paymentsShort,
                    count: summary?.upcomingPayments,
                    kind: _ChipKind.neutral,
                    onTap: () => _open(context, ref, null,
                        kind: ReminderKind.payment),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, Space.sm, Space.lg, Space.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.paymentsUpcomingTotal(
                      s.upcomingPayments, formatTotals(s.upcomingPaymentTotals)),
                  style: tabular(theme.textTheme.bodyMedium),
                ),
                if (s.overduePayments > 0)
                  Text(
                    l.paymentsOverdueTotal(s.overduePayments,
                        formatTotals(s.overduePaymentTotals)),
                    style: tabular(theme.textTheme.bodyMedium)
                        .copyWith(color: theme.colorScheme.error),
                  ),
              ],
            ),
          ),
          if (next != null && next.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.lg, Space.xs, Space.lg, Space.lg),
              child: Text(
                l.noReminders,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else if (next != null)
            for (final item in next)
              ReminderTile(
                item: item,
                now: now,
                onTap: () =>
                    context.push(Routes.reminder(item.reminder.id)),
              ),
        ],
      ),
    );
  }
}

/// Money customers owe (ledger), per currency, and the overdue part.
class _ReceivablesCard extends ConsumerWidget {
  const _ReceivablesCard();

  void _open(BuildContext context, WidgetRef ref, BalanceFilter b) {
    final n = ref.read(customerFilterProvider.notifier);
    n.setBalance(b);
    n.setSort(CustomerSort.balanceHighest);
    context.go(Routes.customers);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final totals = ref.watch(receivablesProvider).value;
    if (totals == null) return const SkeletonBox(height: 96);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: totals.isEmpty
            ? null
            : () => _open(context, ref, BalanceFilter.owing),
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      color: theme.colorScheme.primary),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(l.receivables,
                        style: theme.textTheme.titleMedium),
                  ),
                  if (!totals.isEmpty) const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: Space.sm),
              if (totals.isEmpty)
                Text(l.receivablesEmpty,
                    style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant))
              else ...[
                Text(
                  l.receivablesOwed(totals.customersOwing),
                  style: theme.textTheme.bodyMedium,
                ),
                Text(formatTotals(totals.owed),
                    style: tabular(theme.textTheme.titleLarge)),
                ApproxSdgLine(totals: totals.owed),
                if (totals.overdue.isNotEmpty) ...[
                  const SizedBox(height: Space.sm),
                  InkWell(
                    onTap: () => _open(context, ref, BalanceFilter.overdue),
                    child: Text(
                      l.receivablesOverdue(formatTotals(totals.overdue)),
                      style: tabular(theme.textTheme.bodyMedium)
                          .copyWith(color: theme.colorScheme.error),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
