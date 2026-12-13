import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';

class CustomerFilterNotifier extends Notifier<CustomerFilter> {
  @override
  CustomerFilter build() => const CustomerFilter();

  void setSearch(String value) => state = state.copyWith(search: value);

  void toggleCategory(String id) =>
      state = state.copyWith(categoryIds: _toggle(state.categoryIds, id));

  void toggleSource(String id) =>
      state = state.copyWith(sourceIds: _toggle(state.sourceIds, id));

  void setCity(String? city) => state = state.copyWith(city: () => city);
  void setSort(CustomerSort sort) => state = state.copyWith(sort: sort);

  void clearFilters() =>
      state = CustomerFilter(search: state.search, sort: state.sort);

  static Set<String> _toggle(Set<String> s, String id) =>
      s.contains(id) ? ({...s}..remove(id)) : {...s, id};
}

final customerFilterProvider =
    NotifierProvider<CustomerFilterNotifier, CustomerFilter>(
        CustomerFilterNotifier.new);

final customersListProvider = StreamProvider<List<CustomerListItem>>((ref) {
  final filter = ref.watch(customerFilterProvider);
  final today = ref.watch(todayProvider);
  return ref.watch(customerRepositoryProvider).watchList(filter, today: today);
});

final citiesProvider = StreamProvider<List<String>>(
    (ref) => ref.watch(customerRepositoryProvider).watchCities());
