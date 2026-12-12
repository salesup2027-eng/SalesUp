import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';

class CustomerFilterNotifier extends Notifier<CustomerFilter> {
  @override
  CustomerFilter build() => const CustomerFilter();

  void setSearch(String value) => state = state.copyWith(search: value);
  void setCategory(String? id) => state = state.copyWith(categoryId: () => id);
  void setSource(String? id) => state = state.copyWith(sourceId: () => id);
  void setCity(String? city) => state = state.copyWith(city: () => city);
  void setSort(CustomerSort sort) => state = state.copyWith(sort: sort);
  void clearFilters() => state = CustomerFilter(search: state.search, sort: state.sort);
}

final customerFilterProvider =
    NotifierProvider<CustomerFilterNotifier, CustomerFilter>(
        CustomerFilterNotifier.new);

final customersListProvider = StreamProvider<List<CustomerListItem>>((ref) {
  final filter = ref.watch(customerFilterProvider);
  return ref.watch(customerRepositoryProvider).watchList(filter);
});

final citiesProvider = StreamProvider<List<String>>(
    (ref) => ref.watch(customerRepositoryProvider).watchCities());
