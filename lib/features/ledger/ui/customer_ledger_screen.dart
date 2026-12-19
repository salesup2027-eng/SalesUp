import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/ledger.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/daos/ledger_dao.dart';
import '../../../data/providers.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../reminders/notifications/reminder_text.dart';
import '../providers/ledger_providers.dart';
import 'customer_account_card.dart';
import 'ledger_format.dart';

/// Result returned by the entry form when the entry was deleted.
const ledgerDeletedPrefix = 'deleted:';

/// One customer's account: balances with aging, then every entry.
class CustomerLedgerScreen extends ConsumerWidget {
  const CustomerLedgerScreen({super.key, required this.customerId});

  final String customerId;

  Future<void> _add(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final kind = await showModalBottomSheet<LedgerKind>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in LedgerKind.values)
              ListTile(
                minTileHeight: 56,
                leading: Icon(ledgerKindIcon(k)),
                title: Text(ledgerKindLabel(l, k)),
                subtitle: Text(k.debit ? l.ledgerDebitHint : l.ledgerCreditHint),
                onTap: () => Navigator.of(ctx).pop(k),
              ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
    if (kind == null || !context.mounted) return;
    await _open(context,
        Routes.newLedgerEntry(customerId: customerId, kindCode: kind.code));
  }

  Future<void> _open(BuildContext context, String location) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context);
    final result = await context.push<String>(location);
    if (result == null) return;
    if (result.startsWith(ledgerDeletedPrefix)) {
      final id = result.substring(ledgerDeletedPrefix.length);
      messenger.showSnackBar(SnackBar(
        content: Text(l.ledgerEntryDeleted),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () => container.read(ledgerDaoProvider).restore(id),
        ),
      ));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(l.ledgerEntrySaved)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final customer = ref.watch(_customerProvider(customerId)).value;
    final entries = ref.watch(customerLedgerProvider(customerId));
    return Scaffold(
      appBar: AppBar(
        title: Text(customer == null ? l.account : '${l.account} · ${customer.name}'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: Text(l.addLedgerEntry),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => Center(child: Text('$e')),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 96),
          children: [
            CustomerAccountCard(customerId: customerId, compact: false),
            const SizedBox(height: Space.lg),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Space.xl),
                child: EmptyState(
                  icon: Icons.receipt_long_outlined,
                  message: l.noLedgerEntries,
                ),
              )
            else
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _EntryTile(
                        item: list[i],
                        onTap: () =>
                            _open(context, Routes.ledgerEntry(list[i].entry.id)),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

final _customerProvider = FutureProvider.family(
    (ref, String id) => ref.watch(customerRepositoryProvider).getById(id));

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.item, required this.onTap});

  final LedgerListItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final e = item.entry;
    final kind = item.kind;
    final date = DateFormat.yMMMd(l.localeName).format(DateTime.parse(e.entryDate));
    final method = isAr ? item.methodAr : item.methodEn;
    final details = [
      ltr(e.code),
      if (e.reference != null) e.reference!,
      ?method,
      if (e.chequeNo != null) l.chequeNoShort(e.chequeNo!),
      if (kind.debit && e.dueDate != null && e.dueDate != e.entryDate)
        l.dueOn(DateFormat.yMMMd(l.localeName).format(DateTime.parse(e.dueDate!))),
    ].join(' · ');
    final amount = formatAmount(e.amount, e.currency);
    return ListTile(
      minTileHeight: 64,
      onTap: onTap,
      leading: Icon(ledgerKindIcon(kind),
          color: kind.debit ? theme.colorScheme.onSurfaceVariant : theme.colorScheme.primary),
      title: Text('${ledgerKindLabel(l, kind)} · $date'),
      subtitle: Text(details, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Text(
        amount,
        style: theme.textTheme.titleSmall?.copyWith(
          color: kind.debit ? null : theme.colorScheme.primary,
        ),
      ),
    );
  }
}
