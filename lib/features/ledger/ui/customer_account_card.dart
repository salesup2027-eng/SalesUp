import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ledger.dart';
import '../../../core/router.dart';
import '../../../core/theme.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../reminders/notifications/reminder_text.dart';
import '../providers/ledger_providers.dart';
import 'approx_sdg.dart';
import 'ledger_format.dart';

/// Balance per currency, overdue amount and aging for one customer.
/// [compact] (customer screen) adds the Invoice / Payment / Open buttons.
class CustomerAccountCard extends ConsumerWidget {
  const CustomerAccountCard({
    super.key,
    required this.customerId,
    this.compact = true,
  });

  final String customerId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final balances =
        ref.watch(customerBalancesProvider(customerId)).value ?? const [];
    final owed = {
      for (final b in balances)
        if (b.balance > 0) b.currency: b.balance,
    };

    Widget agingRow(CurrencyBalance b) {
      final parts = [
        for (final bucket in AgingBucket.values)
          if ((b.aging[bucket] ?? 0) > 0)
            '${agingLabel(l, bucket)}: ${formatAmount(b.aging[bucket]!, b.currency)}',
      ];
      if (parts.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Text(parts.join('\n'),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined,
                    color: scheme.primary),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(l.account, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            if (balances.isEmpty)
              Text(l.noLedgerEntries,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant))
            else
              for (final b in balances) ...[
                Text(
                  balanceText(l, b),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: b.overdue > 0 ? scheme.error : null,
                  ),
                ),
                if (b.overdue > 0)
                  Text(
                    l.overdueAmount(formatAmount(b.overdue, b.currency)),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.error),
                  ),
                if (!compact) agingRow(b),
                const SizedBox(height: Space.sm),
              ],
            ApproxSdgLine(totals: owed),
            if (compact) ...[
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => context.push(Routes.newLedgerEntry(
                        customerId: customerId,
                        kindCode: LedgerKind.invoice.code)),
                    icon: Icon(ledgerKindIcon(LedgerKind.invoice)),
                    label: Text(l.ledgerInvoice),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => context.push(Routes.newLedgerEntry(
                        customerId: customerId,
                        kindCode: LedgerKind.payment.code)),
                    icon: Icon(ledgerKindIcon(LedgerKind.payment)),
                    label: Text(l.recordPayment),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        context.push(Routes.customerLedger(customerId)),
                    icon: const Icon(Icons.list_alt),
                    label: Text(l.openAccount),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
