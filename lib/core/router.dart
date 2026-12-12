import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/customers/ui/customer_form_screen.dart';
import '../features/customers/ui/customers_list_screen.dart';
import '../features/home/ui/home_shell.dart';
import '../features/settings/ui/settings_screen.dart';

abstract final class Routes {
  static const customers = '/customers';
  static const newCustomer = '/customers/new';
  static String customer(String id) => '/customers/$id';
  static const settings = '/settings';
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.customers,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.customers,
              builder: (context, state) => const CustomersListScreen(),
              routes: [
                GoRoute(
                  path: 'new',
                  builder: (context, state) => const CustomerFormScreen(),
                ),
                GoRoute(
                  path: ':id',
                  builder: (context, state) =>
                      CustomerFormScreen(customerId: state.pathParameters['id']),
                ),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.settings,
              builder: (context, state) => const SettingsScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
});
