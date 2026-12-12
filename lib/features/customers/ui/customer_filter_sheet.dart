import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/customers_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/customers_providers.dart';

class CustomerFilterSheet extends ConsumerWidget {
  const CustomerFilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final filter = ref.watch(customerFilterProvider);
    final notifier = ref.read(customerFilterProvider.notifier);
    final categories = ref.watch(lookupsProvider(LookupTypes.category)).value ?? const <Lookup>[];
    final sources = ref.watch(lookupsProvider(LookupTypes.source)).value ?? const <Lookup>[];
    final cities = ref.watch(citiesProvider).value ?? const <String>[];
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    String label(Lookup x) => isAr ? x.labelAr : x.labelEn;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.filters, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: ValueKey('cat-${filter.categoryId}'),
              initialValue: filter.categoryId,
              decoration: InputDecoration(labelText: l.category),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(l.all)),
                for (final c in categories)
                  DropdownMenuItem<String?>(value: c.id, child: Text(label(c))),
              ],
              onChanged: notifier.setCategory,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: ValueKey('src-${filter.sourceId}'),
              initialValue: filter.sourceId,
              decoration: InputDecoration(labelText: l.source),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(l.all)),
                for (final s in sources)
                  DropdownMenuItem<String?>(value: s.id, child: Text(label(s))),
              ],
              onChanged: notifier.setSource,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: ValueKey('city-${filter.city}'),
              initialValue: cities.contains(filter.city) ? filter.city : null,
              decoration: InputDecoration(labelText: l.city),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(l.all)),
                for (final c in cities)
                  DropdownMenuItem<String?>(value: c, child: Text(c)),
              ],
              onChanged: notifier.setCity,
            ),
            const SizedBox(height: 20),
            Text(l.sortBy, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<CustomerSort>(
              segments: [
                ButtonSegment(value: CustomerSort.name, label: Text(l.sortName)),
                ButtonSegment(
                    value: CustomerSort.lastContact, label: Text(l.sortLastContact)),
                ButtonSegment(
                    value: CustomerSort.nextFollowUp,
                    label: Text(l.sortNextFollowUp)),
              ],
              selected: {filter.sort},
              onSelectionChanged: (s) => notifier.setSort(s.first),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton(
                  onPressed: filter.activeFilterCount == 0 ? null : notifier.clearFilters,
                  child: Text(l.clearFilters),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.apply),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
