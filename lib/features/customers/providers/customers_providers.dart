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

  void setCity(String? city) => state = state.copyWith(city: () => city);
  void setSort(CustomerSort sort) => state = state.copyWith(sort: sort);

  /// Clears the filter sheet (keeps search, sort and the list chips).
  void clearFilters() => state = CustomerFilter(
        search: state.search,
        sort: state.sort,
        statusIds: state.statusIds,
        classIds: state.classIds,
      );

  void clearAll() => state = CustomerFilter(sort: state.sort);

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

final classificationCountsProvider = StreamProvider<ClassificationCounts>(
    (ref) => ref.watch(customerRepositoryProvider).watchClassificationCounts());
