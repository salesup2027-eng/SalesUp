import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/daos/customers_dao.dart';
import '../../../data/providers.dart';

final byCategoryProvider = StreamProvider<List<NamedCount>>(
    (ref) => ref.watch(customerRepositoryProvider).watchCountsByCategory());

final bySourceProvider = StreamProvider<List<NamedCount>>(
    (ref) => ref.watch(customerRepositoryProvider).watchCountsBySource());

final topCitiesProvider = StreamProvider<List<NamedCount>>(
    (ref) => ref.watch(customerRepositoryProvider).watchTopCities());
