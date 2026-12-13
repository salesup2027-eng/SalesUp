import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/customers/ui/customer_form_screen.dart';
import '../features/customers/ui/customers_list_screen.dart';
import '../features/followups/ui/followups_screen.dart';
import '../features/home/ui/home_screen.dart';
import '../features/home/ui/home_shell.dart';
import '../features/reports/ui/reports_screen.dart';
import '../features/settings/ui/settings_screen.dart';

abstract final class Routes {
  static const home = '/home';
  static const customers = '/customers';
  static const followUps = '/followups';
  static const reports = '/reports';
  static const newCustomer = '/customer/new';
  static String customer(String id) => '/customer/$id';
  static const settings = '/settings';
}

/// Shell branch indexes (bottom bar order).
abstract final class Tabs {
  static const home = 0;
  static const customers = 1;
  static const followUps = 2;
  static const reports = 3;
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.home,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.home,
              builder: (context, state) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.customers,
              builder: (context, state) => const CustomersListScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.followUps,
              builder: (context, state) => const FollowUpsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: Routes.reports,
              builder: (context, state) => const ReportsScreen(),
            ),
          ]),
        ],
      ),
      // Full-screen routes (no bottom bar).
      GoRoute(
        path: Routes.newCustomer,
        builder: (context, state) => const CustomerFormScreen(),
      ),
      GoRoute(
        path: '/customer/:id',
        builder: (context, state) =>
            CustomerFormScreen(customerId: state.pathParameters['id']),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
});
