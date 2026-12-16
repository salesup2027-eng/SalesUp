import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/phone.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';

/// Search-and-pick a customer (name, phone, company or code). Returns the
/// chosen customer, or null.
Future<Customer?> showCustomerPicker(BuildContext context) {
  return showModalBottomSheet<Customer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => const CustomerPickerSheet(),
  );
}

class CustomerPickerSheet extends ConsumerStatefulWidget {
  const CustomerPickerSheet({super.key});

  @override
  ConsumerState<CustomerPickerSheet> createState() =>
      _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends ConsumerState<CustomerPickerSheet> {
  String _query = '';
  late Stream<List<CustomerListItem>> _stream = _search('');

  Stream<List<CustomerListItem>> _search(String q) =>
      ref.read(customerRepositoryProvider).watchList(
            CustomerFilter(
              search: q,
              // Newest first while browsing, so a customer added from here
              // is at the top.
              sort: q.trim().isEmpty
                  ? CustomerSort.recentlyAdded
                  : CustomerSort.name,
            ),
          );

  void _onQuery(String q) {
    setState(() {
      _query = q;
      _stream = _search(q);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.lg, 0, Space.lg, Space.sm),
            child: Text(l.pickCustomer, style: theme.textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: TextField(
              autofocus: true,
              onChanged: _onQuery,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l.searchCustomersHint,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.sm, Space.xs, Space.sm, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push(Routes.newCustomer),
                icon: const Icon(Icons.person_add_alt_1),
                label: Text(l.newCustomer),
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<List<CustomerListItem>>(
              stream: _stream,
              builder: (context, snap) {
                final list = snap.data;
                if (list == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.person_search_outlined,
                    message: _query.trim().isEmpty ? l.noCustomers : l.noResults,
                  );
                }
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (context, i) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final c = list[i].customer;
                    final sub = [
                      c.code,
                      if (c.phone != null) ltr(formatPhoneDisplay(c.phone)),
                      ?c.company,
                    ].join(' · ');
                    return ListTile(
                      minTileHeight: 56,
                      title: Text(c.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(sub,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.of(context).pop(c),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
