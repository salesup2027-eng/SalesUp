import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/daos/lookups_dao.dart';
import '../../ledger/providers/ledger_providers.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../export/workbook_export_sheet.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../providers/customers_providers.dart';
import 'customer_filter_sheet.dart';
import 'customer_tile.dart';

/// Result returned by the customer form when the customer was deleted.
const deletedResultPrefix = 'deleted:';

class CustomersListScreen extends ConsumerStatefulWidget {
  const CustomersListScreen({super.key});

  @override
  ConsumerState<CustomersListScreen> createState() =>
      _CustomersListScreenState();
}

class _CustomersListScreenState extends ConsumerState<CustomersListScreen> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(customerFilterProvider).search);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openForm([String? id]) async {
    final result = await context
        .push<String>(id == null ? Routes.newCustomer : Routes.customer(id));
    if (!mounted || result == null) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (result.startsWith(deletedResultPrefix)) {
      final deletedId = result.substring(deletedResultPrefix.length);
      messenger.showSnackBar(SnackBar(
        content: Text(l.customerDeleted),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => ref.read(customerRepositoryProvider).restore(deletedId),
        ),
      ));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(l.customerSaved)));
    }
  }

  void _openFilters() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const CustomerFilterSheet(),
    );
  }

  /// Full Excel workbook, with the status / class chips as presets.
  Future<void> _export() {
    final filter = ref.read(customerFilterProvider);
    return showWorkbookExportSheet(
      context,
      statusIds: filter.statusIds,
      classIds: filter.classIds,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final filter = ref.watch(customerFilterProvider);
    final notifier = ref.read(customerFilterProvider.notifier);
    final items = ref.watch(customersListProvider);
    final today = ref.watch(todayProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.customers),
        actions: [
          IconButton(
            tooltip: l.importFromExcel,
            onPressed: () => context.push(Routes.importCustomers),
            icon: const Icon(Icons.upload_file_outlined),
          ),
          IconButton(
            tooltip: l.exportToExcel,
            onPressed: _export,
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: l.filters,
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: filter.activeFilterCount > 0,
              label: Text('${filter.activeFilterCount}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 8),
            child: SearchBar(
              controller: _search,
              hintText: l.searchCustomersHint,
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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _ClassificationChips(),
          Expanded(child: items.when(
        data: (list) {
          if (list.isEmpty) {
            return filter.isActive
                ? EmptyState(
                    icon: Icons.search_off,
                    message: l.noResults,
                    actionLabel: l.clearFilters,
                    onAction: () {
                      _search.clear();
                      notifier.clearAll();
                    },
                  )
                : EmptyState(
                    icon: Icons.groups_outlined,
                    message: l.noCustomers,
                    actionLabel: l.addCustomer,
                    onAction: () => _openForm(),
                    secondLabel: l.importFromExcel,
                    onSecond: () => context.push(Routes.importCustomers),
                  );
          }
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) => CustomerTile(
              item: list[index],
              today: today,
              onTap: () => _openForm(list[index].customer.id),
            ),
          );
        },
        loading: () => ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: const [
            SkeletonBox(),
            SizedBox(height: Space.md),
            SkeletonBox(),
            SizedBox(height: Space.md),
            SkeletonBox(),
          ],
        ),
        error: (e, st) => Center(child: Text('$e')),
      )),
        ],
      ),
    );
  }
}

/// One row of chips under the search bar: status (Lead / Active / …) and
/// class (A / B / C), each with its count. Tap again to show all.
class _ClassificationChips extends ConsumerWidget {
  const _ClassificationChips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final filter = ref.watch(customerFilterProvider);
    final notifier = ref.read(customerFilterProvider.notifier);
    final counts = ref.watch(classificationCountsProvider).value;
    final statuses =
        ref.watch(lookupsProvider(LookupTypes.customerStatus)).value ??
            const <Lookup>[];
    final classes =
        ref.watch(lookupsProvider(LookupTypes.customerClass)).value ??
            const <Lookup>[];
    String label(Lookup x, int? n) =>
        '${isAr ? x.labelAr : x.labelEn} · ${n ?? 0}';
    final selectedStatus =
        filter.statusIds.length == 1 ? filter.statusIds.first : null;
    final selectedClass =
        filter.classIds.length == 1 ? filter.classIds.first : null;
    final balances =
        ref.watch(balancesByCustomerProvider).value ?? const {};
    final owingCount =
        balances.values.where((b) => b.any((x) => x.balance > 0)).length;
    final overdueCount =
        balances.values.where((b) => b.any((x) => x.overdue > 0)).length;

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
            horizontal: Space.md, vertical: Space.xs),
        children: [
          ChoiceChip(
            label: Text('${l.all} · ${counts?.total ?? 0}'),
            selected: filter.chipFilterCount == 0,
            onSelected: (_) {
              notifier.setStatus(null);
              notifier.setClass(null);
              notifier.setBalance(BalanceFilter.any);
            },
          ),
          for (final (b, text, n) in [
            (BalanceFilter.owing, l.chipOwesMoney, owingCount),
            (BalanceFilter.overdue, l.chipOverduePayment, overdueCount),
          ])
            if (n > 0 || filter.balance == b)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: Space.sm),
                child: ChoiceChip(
                  avatar: const Icon(Icons.account_balance_wallet_outlined,
                      size: 18),
                  label: Text('$text · $n'),
                  selected: filter.balance == b,
                  onSelected: (on) =>
                      notifier.setBalance(on ? b : BalanceFilter.any),
                ),
              ),
          for (final s in statuses)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: Space.sm),
              child: ChoiceChip(
                label: Text(label(s, counts?.byStatus[s.id])),
                selected: selectedStatus == s.id,
                onSelected: (on) => notifier.setStatus(on ? s.id : null),
              ),
            ),
          const SizedBox(width: Space.md),
          for (final c in classes)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: Space.sm),
              child: ChoiceChip(
                label: Text(label(c, counts?.byClass[c.id])),
                selected: selectedClass == c.id,
                onSelected: (on) => notifier.setClass(on ? c.id : null),
              ),
            ),
        ],
      ),
    );
  }
}
