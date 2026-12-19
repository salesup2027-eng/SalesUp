import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/customers_providers.dart';

/// Filters and sort for the customers list. Changes apply live; the sticky
/// footer shows how many customers match.
class CustomerFilterSheet extends ConsumerWidget {
  const CustomerFilterSheet({super.key});

  Future<void> _pickCity(BuildContext context, WidgetRef ref) async {
    final cities = ref.read(citiesProvider).value ?? const <String>[];
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CityPickerSheet(cities: cities),
    );
    if (picked == null) return; // dismissed
    ref
        .read(customerFilterProvider.notifier)
        .setCity(picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final filter = ref.watch(customerFilterProvider);
    final notifier = ref.read(customerFilterProvider.notifier);
    final categories =
        ref.watch(lookupsProvider(LookupTypes.category)).value ?? const <Lookup>[];
    final sources =
        ref.watch(lookupsProvider(LookupTypes.source)).value ?? const <Lookup>[];
    final types = ref.watch(lookupsProvider(LookupTypes.customerType)).value ??
        const <Lookup>[];
    final matches = ref.watch(customersListProvider).value?.length ?? 0;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    String label(Lookup x) => isAr ? x.labelAr : x.labelEn;

    Widget section(String title) => Padding(
          padding: const EdgeInsetsDirectional.only(
              top: Space.lg, bottom: Space.sm),
          child: Text(title, style: theme.textTheme.titleSmall),
        );

    final sorts = [
      (CustomerSort.name, l.sortName),
      (CustomerSort.recentlyAdded, l.sortRecentlyAdded),
      (CustomerSort.nextFollowUp, l.sortNextFollowUp),
      (CustomerSort.overdueFirst, l.sortOverdueFirst),
      (CustomerSort.lastContact, l.sortLastContact),
      (CustomerSort.balanceHighest, l.sortBalanceHighest),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Text(l.filters, style: theme.textTheme.titleLarge),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.lg, 0, Space.lg, Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  section(l.sortBy),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final (sort, text) in sorts)
                        ChoiceChip(
                          label: Text(text),
                          selected: filter.sort == sort,
                          onSelected: (_) => notifier.setSort(sort),
                        ),
                    ],
                  ),
                  section(l.productInterest),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final c in categories)
                        FilterChip(
                          label: Text(label(c)),
                          selected: filter.productIds.contains(c.id),
                          onSelected: (_) => notifier.toggleProduct(c.id),
                        ),
                    ],
                  ),
                  section(l.customerType),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final t in types)
                        FilterChip(
                          label: Text(label(t)),
                          selected: filter.typeIds.contains(t.id),
                          onSelected: (_) => notifier.toggleType(t.id),
                        ),
                    ],
                  ),
                  section(l.leadSource),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final s in sources)
                        FilterChip(
                          label: Text(label(s)),
                          selected: filter.sourceIds.contains(s.id),
                          onSelected: (_) => notifier.toggleSource(s.id),
                        ),
                    ],
                  ),
                  section(l.city),
                  Material(
                    color: theme.colorScheme.surfaceContainerLowest,
                    shape: RoundedRectangleBorder(
                      borderRadius: Radii.controlAll,
                      side: BorderSide(color: theme.colorScheme.outline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      minTileHeight: 56,
                      leading: const Icon(Icons.location_city_outlined),
                      title: Text(filter.city ?? l.allCities),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _pickCity(context, ref),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Sticky footer.
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Row(
                  children: [
                    TextButton(
                      onPressed: filter.activeFilterCount == 0
                          ? null
                          : notifier.clearFilters,
                      child: Text(l.clear),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52)),
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          l.showCustomers(matches),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Searchable city list. Pops the chosen city, or '' for "All cities".
class _CityPickerSheet extends StatefulWidget {
  const _CityPickerSheet({required this.cities});

  final List<String> cities;

  @override
  State<_CityPickerSheet> createState() => _CityPickerSheetState();
}

class _CityPickerSheetState extends State<_CityPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? widget.cities
        : widget.cities.where((c) => c.toLowerCase().contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  hintText: l.searchCity,
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: Space.sm),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: shown.length + 1,
                itemBuilder: (context, i) => i == 0
                    ? ListTile(
                        minTileHeight: 52,
                        title: Text(l.allCities),
                        onTap: () => Navigator.of(context).pop(''),
                      )
                    : ListTile(
                        minTileHeight: 52,
                        title: Text(shown[i - 1]),
                        onTap: () => Navigator.of(context).pop(shown[i - 1]),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
