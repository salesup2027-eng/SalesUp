import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ledger.dart';
import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';
import '../../ledger/providers/ledger_providers.dart';

class CustomerFilterNotifier extends Notifier<CustomerFilter> {
  @override
  CustomerFilter build() => const CustomerFilter();

  void setSearch(String value) => state = state.copyWith(search: value);

  void toggleCategory(String id) =>
      state = state.copyWith(categoryIds: _toggle(state.categoryIds, id));

  void toggleSource(String id) =>
      state = state.copyWith(sourceIds: _toggle(state.sourceIds, id));

  void toggleClass(String id) =>
      state = state.copyWith(classIds: _toggle(state.classIds, id));
  void toggleType(String id) =>
      state = state.copyWith(typeIds: _toggle(state.typeIds, id));
  void toggleStatus(String id) =>
      state = state.copyWith(statusIds: _toggle(state.statusIds, id));
  void toggleProduct(String id) =>
      state = state.copyWith(productIds: _toggle(state.productIds, id));

  /// Status chip on the list: one status at a time (null = all).
  void setStatus(String? id) =>
      state = state.copyWith(statusIds: id == null ? {} : {id});

  /// Class chip on the list: one class at a time (null = all).
  void setClass(String? id) =>
      state = state.copyWith(classIds: id == null ? {} : {id});

  /// Owes money / Overdue payment chip (tap again for all).
  void setBalance(BalanceFilter b) => state = state.copyWith(balance: b);

  void setCity(String? city) => state = state.copyWith(city: () => city);
  void setSort(CustomerSort sort) => state = state.copyWith(sort: sort);

  /// Clears the filter sheet (keeps search, sort and the list chips).
  void clearFilters() => state = CustomerFilter(
        search: state.search,
        sort: state.sort,
        statusIds: state.statusIds,
        classIds: state.classIds,
        balance: state.balance,
      );

  void clearAll() => state = CustomerFilter(sort: state.sort);

  static Set<String> _toggle(Set<String> s, String id) =>
      s.contains(id) ? ({...s}..remove(id)) : {...s, id};
}

final customerFilterProvider =
    NotifierProvider<CustomerFilterNotifier, CustomerFilter>(
        CustomerFilterNotifier.new);

/// The customers list: search and filters in SQL, then the ledger filter
/// and the balance sort (0.8.0) when they are used.
final customersListProvider =
    StreamProvider<List<CustomerListItem>>((ref) async* {
  final filter = ref.watch(customerFilterProvider);
  final today = ref.watch(todayProvider);
  final stream =
      ref.watch(customerRepositoryProvider).watchList(filter, today: today);
  final needsLedger = filter.balance != BalanceFilter.any ||
      filter.sort == CustomerSort.balanceHighest;
  if (!needsLedger) {
    yield* stream;
    return;
  }
  final balances = await ref.watch(balancesByCustomerProvider.future);
  final rate = (await ref.watch(currentRateProvider.future))?.sdgPerUsd;
  yield* stream.map((items) =>
      applyBalanceFilter(items, balances, filter, sdgPerUsd: rate));
});

/// Keeps customers that match [filter.balance] and, for the balance sort,
/// puts the largest amount owed first: SDG plus USD × rate when a rate is
/// set, otherwise SDG first then USD. Customers who owe nothing go last.
List<CustomerListItem> applyBalanceFilter(
  List<CustomerListItem> items,
  Map<String, List<CurrencyBalance>> balances,
  CustomerFilter filter, {
  double? sdgPerUsd,
}) {
  bool owes(String id) =>
      balances[id]?.any((b) => b.balance > 0) ?? false;
  bool overdue(String id) =>
      balances[id]?.any((b) => b.overdue > 0) ?? false;
  var out = switch (filter.balance) {
    BalanceFilter.any => items,
    BalanceFilter.owing => items.where((i) => owes(i.customer.id)).toList(),
    BalanceFilter.overdue =>
      items.where((i) => overdue(i.customer.id)).toList(),
  };
  if (filter.sort == CustomerSort.balanceHighest) {
    double amount(String id, String currency) =>
        balances[id]
            ?.where((b) => b.currency == currency)
            .fold<double>(0, (s, b) => s + b.balance) ??
        0;
    double key(String id) => sdgPerUsd == null
        ? amount(id, 'SDG')
        : amount(id, 'SDG') + amount(id, 'USD') * sdgPerUsd;
    out = [...out]..sort((a, b) {
        final c = key(b.customer.id).compareTo(key(a.customer.id));
        if (c != 0 || sdgPerUsd != null) return c;
        return amount(b.customer.id, 'USD')
            .compareTo(amount(a.customer.id, 'USD'));
      });
  }
  return out;
}

final citiesProvider = StreamProvider<List<String>>(
    (ref) => ref.watch(customerRepositoryProvider).watchCities());

final classificationCountsProvider = StreamProvider<ClassificationCounts>(
    (ref) => ref.watch(customerRepositoryProvider).watchClassificationCounts());
