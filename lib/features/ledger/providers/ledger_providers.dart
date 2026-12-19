import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ledger.dart';
import '../../../data/daos/ledger_dao.dart';
import '../../../data/db/database.dart';
import '../../../data/providers.dart';

/// Balances of every customer with ledger entries, by customer id.
final balancesByCustomerProvider =
    StreamProvider<Map<String, List<CurrencyBalance>>>((ref) => ref
        .watch(ledgerDaoProvider)
        .watchBalancesByCustomer(today: ref.watch(todayProvider)));

/// Owed and overdue totals per currency (Home).
final receivablesProvider = StreamProvider<ReceivableTotals>((ref) => ref
    .watch(ledgerDaoProvider)
    .watchReceivables(today: ref.watch(todayProvider)));

/// One customer's balances per currency.
final customerBalancesProvider =
    StreamProvider.family<List<CurrencyBalance>, String>((ref, customerId) =>
        ref
            .watch(ledgerDaoProvider)
            .watchCustomerBalances(customerId, today: ref.watch(todayProvider)));

/// One customer's entries, in the order chosen in Settings (decision #5).
final customerLedgerProvider =
    StreamProvider.family<List<LedgerListItem>, String>((ref, customerId) {
  final newestFirst =
      (ref.watch(settingsProvider).value?.ledgerSort ?? 'newest') != 'oldest';
  return ref
      .watch(ledgerDaoProvider)
      .watchForCustomer(customerId, newestFirst: newestFirst);
});

/// Exchange rate history, newest first.
final exchangeRatesProvider = StreamProvider<List<ExchangeRate>>(
    (ref) => ref.watch(ledgerDaoProvider).watchRates());

/// The current SDG per USD rate, or null when none is set.
final currentRateProvider = StreamProvider<ExchangeRate?>(
    (ref) => ref.watch(ledgerDaoProvider).watchCurrentRate());
