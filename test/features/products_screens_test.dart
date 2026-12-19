import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:salesup/core/customer_code.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/core/widgets.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/products_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/customers/ui/customer_form_screen.dart';
import 'package:salesup/features/products/ui/customer_products_section.dart';
import 'package:salesup/features/products/ui/product_form_screen.dart';
import 'package:salesup/features/products/ui/products_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

Future<void> _pump(WidgetTester tester, AppDatabase db, Widget home,
    {Locale locale = const Locale('en'),
    double textScale = 1.0,
    required Finder readyWhen}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      minuteClockProvider.overrideWith(
          (ref) => Stream.value(DateTime.utc(2026, 12, 15, 10, 0))),
    ],
    child: MaterialApp(
      locale: locale,
      theme: buildTheme(Brightness.light, arabic: locale.languageCode == 'ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  ));
  for (var n = 0; n < 60; n++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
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

void _tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(800, 3200);
  addTearDown(tester.view.reset);
}

Future<void> _scrollAll(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}


Future<void> _settle(WidgetTester tester, Finder readyWhen) async {
  for (var n = 0; n < 60; n++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        readyWhen.evaluate().isNotEmpty) {
      break;
    }
  }
}

Future<(String, String)> _seed(AppDatabase db) async {
  late String productId;
  late String customerId;
  final gen =
      (await LookupsDao(db).getByCode(LookupTypes.category, 'GENSETS'))!.id;
  final dao = ProductsDao(db);
  final p = await dao.insert(ProductDraft(
      name: 'Diesel generator 100 kVA with automatic transfer switch',
      categoryId: gen,
      brand: 'Perkins',
      model: '1104C-44TAG2',
      priceSdg: 45000000,
      priceUsd: 18000,
      stockQty: 3));
  productId = p.id;
  final c = await CustomersDao(db).insert(
      const CustomerDraft(name: 'Red Sea Trading', phone: '+249912000001'),
      const CodeSettings());
  customerId = c.id;
  await dao.addLink(
      customerId: customerId,
      productId: productId,
      relation: ProductRelation.owned,
      serialNo: 'PK-2026-000123',
      purchaseDate: '2026-03-01');
  return (productId, customerId);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('new product: name required, saved, shown in the list',
      (tester) async {
    _tall(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (c, s) => const ProductsScreen()),
      GoRoute(
          path: '/product/new', builder: (c, s) => const ProductFormScreen()),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildTheme(Brightness.light, arabic: false),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
      ),
    ));
    await _settle(tester, find.text('No products yet. Add your first product.'));
    expect(find.text('No products yet. Add your first product.'), findsOneWidget);

    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester, find.byType(SaveBar));
    expect(find.text('Product code'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Product name *'), 'Solar panel 550 W');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Price (USD)'), '120');
    await tester.tap(find.text('Save'));
    await _settle(tester, find.text('Solar panel 550 W'));
    expect(find.text('Solar panel 550 W'), findsOneWidget);
    expect(find.text('Product saved'), findsOneWidget);
    expect(find.textContaining('120 USD'), findsOneWidget);
    final saved = await tester.runAsync(
        () => ProductsDao(db).list(const ProductFilter()));
    expect(saved!.single.product.code, 'P-0001');
    expect(saved.single.product.priceUsd, 120);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await db.close();
    });
  });

  testWidgets('products list: Arabic, 320 dp, large text, no overflow',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() => _seed(db));
    await _pump(tester, db, const ProductsScreen(),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(ProductTile));
    expect(tester.takeException(), isNull);
    expect(find.text('المنتجات'), findsOneWidget);
    expect(find.byType(ProductTile), findsOneWidget);
    expect(find.textContaining('مولدات'), findsWidgets);
    await _dispose(tester, db);
  });

  testWidgets('product form lists its customers (Arabic, 320 dp)',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final ids = await tester.runAsync(() => _seed(db));
    await _pump(tester, db, ProductFormScreen(productId: ids!.$1),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(SaveBar));
    expect(tester.takeException(), isNull);
    await _scrollAll(tester);
    expect(find.text('Red Sea Trading'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('customer form shows owned product (Arabic, 320 dp)',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    final ids = await tester.runAsync(() => _seed(db));
    await _pump(tester, db, CustomerFormScreen(customerId: ids!.$2),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(SaveBar));
    expect(tester.takeException(), isNull);
    // 0.8.0 puts the Account card at the top, so the section sits lower:
    // scroll until the owned unit itself is on screen.
    await tester.scrollUntilVisible(
        find.textContaining('PK-2026-000123'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.byType(CustomerProductsSection), findsOneWidget);
    expect(find.textContaining('PK-2026-000123'), findsOneWidget);
    expect(find.text('يمتلك'), findsOneWidget);
    expect(find.text('مهتم بـ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _scrollAll(tester);
    await _dispose(tester, db);
  });

  testWidgets('new customer: products need a saved customer', (tester) async {
    _tall(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, const CustomerFormScreen(),
        readyWhen: find.byType(SaveBar));
    expect(find.text('Save the customer first, then add products.'),
        findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('link sheet: owned shows serial and date (Arabic, 320 dp)',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(
        tester,
        db,
        const Scaffold(
          body: LinkDetailsSheet(
            productName: 'Diesel generator 100 kVA',
            canRemove: true,
            initial: LinkDetails(
                relation: ProductRelation.owned,
                qty: 2,
                serialNo: 'PK-1',
                purchaseDate: '2026-03-01'),
          ),
        ),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(SegmentedButton<String>));
    expect(tester.takeException(), isNull);
    expect(find.text('الرقم التسلسلي'), findsOneWidget);
    expect(find.text('تاريخ الشراء'), findsOneWidget);
    expect(find.text('إزالة'), findsOneWidget);
    await _dispose(tester, db);
  });
}
