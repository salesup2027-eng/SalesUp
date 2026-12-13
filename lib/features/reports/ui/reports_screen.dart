import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/reports_providers.dart';

/// Customer snapshot (charts arrive with the Reports phase).
class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final byCategory = ref.watch(byCategoryProvider);
    final bySource = ref.watch(bySourceProvider);
    final cities = ref.watch(topCitiesProvider);

    final loaded = byCategory.hasValue && bySource.hasValue && cities.hasValue;
    final noData = loaded &&
        byCategory.value!.isEmpty &&
        bySource.value!.isEmpty &&
        cities.value!.isEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(l.navReports)),
      body: !loaded
          ? const Padding(
              padding: EdgeInsets.all(Space.lg),
              child: Column(children: [
                SkeletonBox(height: 160),
                SizedBox(height: Space.md),
                SkeletonBox(height: 160),
              ]),
            )
          : noData
              ? EmptyState(
                  icon: Icons.bar_chart_outlined,
                  message: l.noReportData,
                  actionLabel: l.addCustomer,
                  onAction: () => context.push(Routes.newCustomer),
                )
              : ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                      Space.lg, 0, Space.lg, 96),
                  children: [
                    _BarsCard(title: l.byCategory, items: byCategory.value!),
                    const SizedBox(height: Space.md),
                    _BarsCard(title: l.bySource, items: bySource.value!),
                    const SizedBox(height: Space.md),
                    _BarsCard(title: l.topCities, items: cities.value!),
                  ],
                ),
    );
  }
}

class _BarsCard extends StatelessWidget {
  const _BarsCard({required this.title, required this.items});

  final String title;
  final List<NamedCount> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final max = items.fold<int>(0, (m, e) => e.count > m ? e.count : m);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: Space.md),
            if (items.isEmpty)
              Text('–', style: theme.textTheme.bodyMedium)
            else
              for (final e in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isAr ? e.labelAr : e.labelEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            '${e.count}',
                            style: tabular(theme.textTheme.labelLarge),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.xs),
                      ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(4)),
                        child: LinearProgressIndicator(
                          value: max == 0 ? 0 : e.count / max,
                          minHeight: 8,
                          color: scheme.primary,
                          backgroundColor: scheme.primaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
