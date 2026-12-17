import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/products_dao.dart';
import '../../../data/providers.dart';

class ProductFilterNotifier extends Notifier<ProductFilter> {
  @override
  ProductFilter build() => const ProductFilter();

  void setSearch(String value) => state = state.copyWith(search: value);

  /// One category at a time (null = all).
  void setCategory(String? id) => state = state.copyWith(categoryId: () => id);

  void clear() => state = const ProductFilter();
}

/// Search and category chip of the Products screen.
final productFilterProvider =
    NotifierProvider<ProductFilterNotifier, ProductFilter>(
        ProductFilterNotifier.new);

final productsListProvider = StreamProvider<List<ProductListItem>>((ref) =>
    ref.watch(productsDaoProvider).watchList(ref.watch(productFilterProvider)));

/// Products offered now, for the customer product picker (own search).
final productPickerProvider =
    StreamProvider.family<List<ProductListItem>, String>((ref, search) => ref
        .watch(productsDaoProvider)
        .watchList(ProductFilter(search: search, activeOnly: true)));

/// A customer's interested / owned products.
final customerProductsProvider =
    StreamProvider.family<List<CustomerProductItem>, String>((ref, customerId) =>
        ref.watch(productsDaoProvider).watchForCustomer(customerId));

/// Customers linked to a product.
final productCustomersProvider =
    StreamProvider.family<List<ProductCustomerItem>, String>((ref, productId) =>
        ref.watch(productsDaoProvider).watchForProduct(productId));
