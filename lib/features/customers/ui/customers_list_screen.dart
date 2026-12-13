import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/brand_mark.dart';
import '../../../core/router.dart';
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
      showDragHandle: true,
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
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SearchBar(
              controller: _search,
              hintText: l.searchCustomersHint,
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: notifier.setSearch,
              trailing: [
                if (filter.search.isNotEmpty)
                  IconButton(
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
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!filter.isActive) ...[
                      const SalesUpMark(size: 72),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      filter.isActive ? l.noResults : l.noCustomers,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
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
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('$e')),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(l.addCustomer),
      ),
    );
  }
}
