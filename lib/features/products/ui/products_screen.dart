import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../../data/daos/products_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../export/excel_export.dart';
import '../../export/export_sheet.dart';
import '../providers/products_providers.dart';
import 'product_form_screen.dart';
import 'product_format.dart';

/// Product catalog: search, category chips, list, "New product".
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(productFilterProvider).search;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open([String? id]) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await context
        .push<String>(id == null ? Routes.newProduct : Routes.product(id));
    if (result != null && result.startsWith(productSavedResult)) {
      messenger.showSnackBar(SnackBar(content: Text(l.productSaved)));
    } else if (result != null && result.startsWith(productDeletedPrefix)) {
      final deletedId = result.substring(productDeletedPrefix.length);
      final dao = ref.read(productsDaoProvider);
      messenger.showSnackBar(SnackBar(
        content: Text(l.productDeleted),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => dao.restore(deletedId),
        ),
      ));
    }
  }

  Future<void> _export() async {
    final l = AppLocalizations.of(context);
    final items = await ref
        .read(productsDaoProvider)
        .list(ref.read(productFilterProvider));
    final today = ref.read(todayProvider);
    if (!mounted) return;
    await showExportSheet(
      context,
      title: l.exportProducts,
      summary: l.exportProductsSummary(items.length),
      fileName: exportFileName('Products', today),
      build: (arabic) async => buildProductsXlsx(items, arabic: arabic),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final filter = ref.watch(productFilterProvider);
    final notifier = ref.read(productFilterProvider.notifier);
    final items = ref.watch(productsListProvider);
    final isFiltered =
        filter.search.trim().isNotEmpty || filter.categoryId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.products),
        actions: [
          IconButton(
            tooltip: l.exportToExcel,
            onPressed: _export,
            icon: const Icon(Icons.ios_share),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
            child: SearchBar(
              controller: _search,
              hintText: l.searchProductsHint,
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: notifier.setSearch,
              trailing: [
                if (filter.search.isNotEmpty)
                  IconButton(
                    tooltip: l.clear,
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _search.clear();
                      notifier.setSearch('');
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: Text(l.newProduct),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CategoryChips(),
          Expanded(
            child: items.when(
              data: (list) {
                if (list.isEmpty) {
                  return isFiltered
                      ? EmptyState(
                          icon: Icons.search_off,
                          message: l.noResults,
                          actionLabel: l.clearFilters,
                          onAction: () {
                            _search.clear();
                            notifier.clear();
                          },
                        )
                      : EmptyState(
                          icon: Icons.inventory_2_outlined,
                          message: l.noProducts,
                          actionLabel: l.newProduct,
                          onAction: () => _open(),
                        );
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) => ProductTile(
                    item: list[index],
                    onTap: () => _open(list[index].product.id),
                  ),
                );
              },
              loading: () => ListView(
                padding: const EdgeInsets.all(Space.lg),
                children: const [
                  SkeletonBox(),
                  SizedBox(height: Space.md),
                  SkeletonBox(),
                ],
              ),
              error: (e, st) => Center(child: Text('$e')),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChips extends ConsumerWidget {
  const _CategoryChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final filter = ref.watch(productFilterProvider);
    final notifier = ref.read(productFilterProvider.notifier);
    final categories =
        ref.watch(lookupsProvider(LookupTypes.category)).value ??
            const <Lookup>[];
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.xs),
        children: [
          ChoiceChip(
            label: Text(l.all),
            selected: filter.categoryId == null,
            onSelected: (_) => notifier.setCategory(null),
          ),
          for (final c in categories)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: Space.sm),
              child: ChoiceChip(
                label: Text(isAr ? c.labelAr : c.labelEn),
                selected: filter.categoryId == c.id,
                onSelected: (on) => notifier.setCategory(on ? c.id : null),
              ),
            ),
        ],
      ),
    );
  }
}

/// Icon for a product category code.
IconData categoryIcon(String? code) => switch (code) {
      'GENSETS' => Icons.electrical_services,
      'SOLAR' => Icons.solar_power_outlined,
      'TRACTORS' => Icons.agriculture_outlined,
      'SPARE_PARTS' => Icons.build_outlined,
      'SERVICE' => Icons.handyman_outlined,
      _ => Icons.inventory_2_outlined,
    };

/// One product row: name, code · category · brand/model, prices, counts.
class ProductTile extends ConsumerWidget {
  const ProductTile({super.key, required this.item, this.onTap, this.trailing});

  final ProductListItem item;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final p = item.product;
    final category = categoryLabel(item, arabic: isAr);
    final code = p.categoryId == null
        ? null
        : ref
            .watch(lookupsProvider(LookupTypes.category))
            .value
            ?.where((c) => c.id == p.categoryId)
            .firstOrNull
            ?.code;
    final line2 = [p.code, ?category, brandModel(p)]
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final prices = formatPrices(p);
    final counts = [
      if (item.interestedCount > 0) l.interestedCount(item.interestedCount),
      if (item.ownedCount > 0) l.ownedUnits(formatQty(item.ownedCount)),
      if (p.stockQty != null) l.stockShort(formatQty(p.stockQty!)),
      if (!p.active) l.hidden,
    ].join(' · ');

    return Opacity(
      opacity: p.active ? 1 : 0.6,
      child: ListTile(
        onTap: onTap,
        leading: MintIconTile(icon: categoryIcon(code), size: 44),
        title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line2, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (prices.isNotEmpty)
              Text(
                prices,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (counts.isNotEmpty)
              Text(counts, style: theme.textTheme.bodySmall),
          ],
        ),
        trailing: trailing,
        isThreeLine: prices.isNotEmpty || counts.isNotEmpty,
      ),
    );
  }
}
