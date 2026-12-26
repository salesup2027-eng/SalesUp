import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/core/ledger.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/core/widgets.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/ledger_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/customers/providers/customers_providers.dart';
import 'package:salesup/features/ledger/ui/customer_ledger_screen.dart';
import 'package:salesup/features/ledger/ui/ledger_entry_form_screen.dart';
import 'package:salesup/features/settings/ui/exchange_rate_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester,
  AppDatabase db,
  Widget home, {
  Locale locale = const Locale('en'),
  required Finder readyWhen,
  GoRouter? router,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        todayProvider.overrideWithValue('2026-12-19'),
      ],
      child: router != null
          ? MaterialApp.router(
              routerConfig: router,
              locale: locale,
              theme: buildTheme(
                Brightness.light,
                arabic: locale.languageCode == 'ar',
              ),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
            )
          : MaterialApp(
              locale: locale,
              theme: buildTheme(
                Brightness.light,
                arabic: locale.languageCode == 'ar',
              ),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: home,
            ),
    ),
  );
  await _settle(tester, readyWhen);
}

Future<void> _settle(WidgetTester tester, Finder readyWhen) async {
  for (var n = 0; n < 60; n++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        readyWhen.evaluate().isNotEmpty) {
      break;
    }
  }
}

Future<void> _dispose(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await db.close();
  });
}

void _narrow(WidgetTester tester) {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = const Size(640, 1280); // 320 x 640 dp
  addTearDown(tester.view.reset);
}

Future<void> _scrollAll(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}

Future<String> _customer(AppDatabase db, String name) async =>
    (await CustomersDao(db).insert(
      CustomerDraft(name: name, phone: '+249912000001'),
      const CodeSettings(),
    )).id;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('payment form: Arabic 320 dp, Bankak chip, saves the entry', (
    tester,
  ) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final id = (await tester.runAsync(
      () => _customer(db, 'شركة بورتسودان للطاقة'),
    ))!;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (c, s) => const Scaffold(body: Text('home')),
        ),
        GoRoute(
          path: '/form',
          builder: (c, s) => LedgerEntryFormScreen(
            customerId: id,
            kindCode: LedgerKind.payment.code,
          ),
        ),
      ],
    );
    await _pump(
      tester,
      db,
      const SizedBox(),
      locale: const Locale('ar'),
      router: router,
      readyWhen: find.text('home'),
    );
    router.push('/form');
    await _settle(tester, find.byType(SaveBar));
    expect(tester.takeException(), isNull);
    // A long weekday name wraps and can push the amount below the screen.
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'المبلغ *'),
      50,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'المبلغ *'),
      '1,250,000',
    );
    await tester.scrollUntilVisible(
      find.text('بنكك'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('بنكك'));
    await tester.pumpAndSettle();
    expect(find.text('بنكك'), findsOneWidget);
    await tester.tap(find.text('بنكك'));
    await tester.pump();
    await _scrollAll(tester);
    await tester.tap(find.byType(SaveBar));
    await _settle(tester, find.text('home'));
    expect(find.text('home'), findsOneWidget);
    final rows = (await tester.runAsync(
      () => LedgerDao(db).watchForCustomer(id).first,
    ))!;
    expect(rows.single.entry.amount, 1250000);
    expect(rows.single.kind, LedgerKind.payment);
    expect(rows.single.methodEn, 'Bankak');
    await _dispose(tester, db);
  });

  testWidgets('account screen: balance, overdue, aging and entries (Arabic)', (
    tester,
  ) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final id = (await tester.runAsync(() async {
      final id = await _customer(db, 'Red Sea Farms');
      final dao = LedgerDao(db);
      await dao.insert(
        LedgerDraft(
          customerId: id,
          kind: LedgerKind.invoice,
          entryDate: '2026-11-01',
          amount: 3000000,
          currency: 'SDG',
          reference: 'INV-7',
        ),
      );
      await dao.insert(
        LedgerDraft(
          customerId: id,
          kind: LedgerKind.payment,
          entryDate: '2026-12-01',
          amount: 1000000,
          currency: 'SDG',
        ),
      );
      await dao.insert(
        LedgerDraft(
          customerId: id,
          kind: LedgerKind.invoice,
          entryDate: '2026-12-10',
          amount: 5000,
          currency: 'USD',
        ),
      );
      await dao.addRate('2026-12-18', 2500);
      return id;
    }))!;
    await _pump(
      tester,
      db,
      CustomerLedgerScreen(customerId: id),
      locale: const Locale('ar'),
      readyWhen: find.textContaining('INV-7'),
    );
    expect(tester.takeException(), isNull);
    await _settle(tester, find.textContaining('2,000,000 SDG'));
    expect(find.textContaining('2,000,000 SDG'), findsWidgets);
    expect(find.textContaining('5,000 USD'), findsWidgets);
    expect(find.textContaining('≈'), findsOneWidget);
    expect(find.textContaining('متأخر 31–60 يوماً'), findsOneWidget);
    await _scrollAll(tester);
    await _dispose(tester, db);
  });

  testWidgets('exchange rate screen: add a rate (English)', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(
      tester,
      db,
      const ExchangeRateScreen(),
      readyWhen: find.text('Add rate'),
    );
    await tester.tap(find.text('Add rate'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2,550');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _settle(tester, find.text('Current rate'));
    expect(find.textContaining('1 USD = 2,550 SDG'), findsOneWidget);
    await _dispose(tester, db);
  });

  test('customers list: owes / overdue filter and balance sort', () {
    CustomerListItem item(String id, String name) => CustomerListItem(
      customer: Customer(
        id: id,
        createdAt: '',
        updatedAt: '',
        deviceId: '',
        code: id,
        name: name,
      ),
    );
    List<CurrencyBalance> bal(double sdg, double usd, {bool late = false}) =>
        computeBalances([
          if (sdg > 0)
            LedgerLine(
              kind: LedgerKind.invoice,
              amount: sdg,
              currency: 'SDG',
              entryDate: late ? '2026-11-01' : '2026-12-30',
            ),
          if (usd > 0)
            LedgerLine(
              kind: LedgerKind.invoice,
              amount: usd,
              currency: 'USD',
              entryDate: '2026-12-30',
            ),
        ], today: '2026-12-19');
    final items = [item('a', 'A'), item('b', 'B'), item('c', 'C')];
    final balances = {'a': bal(100000, 0, late: true), 'b': bal(0, 100)};
    String names(List<CustomerListItem> l) =>
        l.map((i) => i.customer.name).join();
    expect(
      names(
        applyBalanceFilter(
          items,
          balances,
          const CustomerFilter(balance: BalanceFilter.owing),
        ),
      ),
      'AB',
    );
    expect(
      names(
        applyBalanceFilter(
          items,
          balances,
          const CustomerFilter(balance: BalanceFilter.overdue),
        ),
      ),
      'A',
    );
    // With a rate: 100 USD × 2,500 = 250,000 SDG > 100,000 SDG.
    expect(
      names(
        applyBalanceFilter(
          items,
          balances,
          const CustomerFilter(sort: CustomerSort.balanceHighest),
          sdgPerUsd: 2500,
        ),
      ),
      'BAC',
    );
    // Without a rate: SDG first.
    expect(
      names(
        applyBalanceFilter(
          items,
          balances,
          const CustomerFilter(sort: CustomerSort.balanceHighest),
        ),
      ),
      'ABC',
    );
  });
}
