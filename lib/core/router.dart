import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/customers/ui/customer_form_screen.dart';
import '../features/customers/ui/customers_list_screen.dart';
import '../features/followups/ui/followups_screen.dart';
import '../features/followups/ui/interaction_form_screen.dart';
import '../features/home/ui/home_screen.dart';
import '../features/import/ui/customer_import_screen.dart';
import '../features/home/ui/home_shell.dart';
import '../features/backup/ui/backup_screen.dart';
import '../features/ledger/ui/customer_ledger_screen.dart';
import '../features/ledger/ui/ledger_entry_form_screen.dart';
import '../features/lock/ui/lock_settings_screen.dart';
import '../features/settings/ui/exchange_rate_screen.dart';
import '../features/products/ui/product_form_screen.dart';
import '../features/products/ui/products_screen.dart';
import '../features/reminders/ui/reminder_form_screen.dart';
import '../features/reminders/ui/reminders_screen.dart';
import '../features/reports/ui/reports_screen.dart';
import '../features/settings/ui/lookup_list_screen.dart';
import '../features/settings/ui/settings_screen.dart';

abstract final class Routes {
  static const home = '/home';
  static const customers = '/customers';
  static const followUps = '/followups';
  static const reports = '/reports';
  static const newCustomer = '/customer/new';
  static const importCustomers = '/import/customers';
  static String customer(String id) => '/customer/$id';
  static const settings = '/settings';

  /// New follow-up; optional pre-selected customer, contact type code and
  /// "start recording a voice note".
  static String newFollowUp({
    String? customerId,
    String? typeCode,
    bool record = false,
  }) {
    final q = <String, String>{
      'customer': ?customerId,
      'type': ?typeCode,
      if (record) 'record': '1',
    };
    return Uri(path: '/followup/new', queryParameters: q.isEmpty ? null : q)
        .toString();
  }

  static String followUp(String id) => '/followup/$id';

  static const reminders = '/reminders';

  /// New reminder; optional customer and kind (MEETING / PAYMENT / CALL).
  static String newReminder({String? customerId, String? kindCode}) {
    final q = <String, String>{
      'customer': ?customerId,
      'kind': ?kindCode,
    };
    return Uri(path: '/reminder/new', queryParameters: q.isEmpty ? null : q)
        .toString();
  }

  static String reminder(String id) => '/reminder/$id';
  static String lookupList(String type) => '/settings/lists/$type';

  static const products = '/products';
  static const newProduct = '/product/new';
  static String product(String id) => '/product/$id';

  // 0.8.0
  static String customerLedger(String customerId) =>
      '/customer/$customerId/ledger';

  /// New ledger entry; optional customer, kind code and the payment
  /// reminder it collects.
  static String newLedgerEntry(
      {String? customerId, String? kindCode, String? reminderId}) {
    final q = <String, String>{
      'customer': ?customerId,
      'kind': ?kindCode,
      'reminder': ?reminderId,
    };
    return Uri(path: '/ledger/new', queryParameters: q.isEmpty ? null : q)
        .toString();
  }

  static String ledgerEntry(String id) => '/ledger/$id';
  static const backup = '/settings/backup';
  static const appLock = '/settings/lock';
  static const exchangeRate = '/settings/exchange-rate';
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
        path: Routes.importCustomers,
        builder: (context, state) => const CustomerImportScreen(),
      ),
      GoRoute(
        path: '/customer/:id',
        builder: (context, state) =>
            CustomerFormScreen(customerId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/customer/:id/ledger',
        builder: (context, state) =>
            CustomerLedgerScreen(customerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/ledger/new',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return LedgerEntryFormScreen(
            customerId: q['customer'],
            kindCode: q['kind'],
            reminderId: q['reminder'],
          );
        },
      ),
      GoRoute(
        path: '/ledger/:id',
        builder: (context, state) =>
            LedgerEntryFormScreen(entryId: state.pathParameters['id']),
      ),
      GoRoute(
        path: Routes.backup,
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: Routes.appLock,
        builder: (context, state) => const LockSettingsScreen(),
      ),
      GoRoute(
        path: Routes.exchangeRate,
        builder: (context, state) => const ExchangeRateScreen(),
      ),
      GoRoute(
        path: '/followup/new',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return InteractionFormScreen(
            customerId: q['customer'],
            typeCode: q['type'],
            startRecording: q['record'] == '1',
          );
        },
      ),
      GoRoute(
        path: '/followup/:id',
        builder: (context, state) =>
            InteractionFormScreen(interactionId: state.pathParameters['id']),
      ),
      GoRoute(
        path: Routes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/lists/:type',
        builder: (context, state) =>
            LookupListScreen(type: state.pathParameters['type']!),
      ),
      GoRoute(
        path: Routes.products,
        builder: (context, state) => const ProductsScreen(),
      ),
      GoRoute(
        path: Routes.newProduct,
        builder: (context, state) => const ProductFormScreen(),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (context, state) =>
            ProductFormScreen(productId: state.pathParameters['id']),
      ),
      GoRoute(
        path: Routes.reminders,
        builder: (context, state) => const RemindersScreen(),
      ),
      GoRoute(
        path: '/reminder/new',
        builder: (context, state) {
          final q = state.uri.queryParameters;
          return ReminderFormScreen(
              customerId: q['customer'], kindCode: q['kind']);
        },
      ),
      GoRoute(
        path: '/reminder/:id',
        builder: (context, state) =>
            ReminderFormScreen(reminderId: state.pathParameters['id']),
      ),
    ],
  );
});
