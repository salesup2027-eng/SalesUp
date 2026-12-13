import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/providers.dart';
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
      body: items.when(
        data: (list) {
          if (list.isEmpty) {
            return filter.isActive
                ? EmptyState(
                    icon: Icons.search_off,
                    message: l.noResults,
                    actionLabel: l.clearFilters,
                    onAction: () {
                      _search.clear();
                      notifier.setSearch('');
                      notifier.clearFilters();
                    },
                  )
                : EmptyState(
                    icon: Icons.groups_outlined,
                    message: l.noCustomers,
                    actionLabel: l.addCustomer,
                    onAction: () => _openForm(),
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
      ),
    );
  }
}
