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
            Row(
              children: [
                for (final (sort, icon, text) in [
                  (CustomerSort.name, Icons.sort_by_alpha, l.sortName),
                  (CustomerSort.lastContact, Icons.history, l.sortLastContact),
                  (CustomerSort.nextFollowUp, Icons.event, l.sortNextFollowUp),
                ]) ...[
                  if (sort != CustomerSort.name) const SizedBox(width: 12),
                  Expanded(
                    child: SortTile(
                      icon: icon,
                      label: text,
                      selected: filter.sort == sort,
                      onTap: () => notifier.setSort(sort),
                    ),
                  ),
                ],
              ],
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

/// A large square choice tile (sort options): icon over label, whole tile
/// tappable, filled with the brand colour when selected.
class SortTile extends StatelessWidget {
  const SortTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primary : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? scheme.primary : scheme.outline,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AspectRatio(
            aspectRatio: 1,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 28, color: fg),
                  const SizedBox(height: 8),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: fg,
                          fontWeight: selected ? FontWeight.w700 : null,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
