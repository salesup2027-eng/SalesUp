import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/import/ui/customer_import_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

const _file = 'Name,Phone,City,Source,Fax\n'
    'Ali Omer,0912000001,Port Sudan,Referral,1\n'
    'Sara,0912000002,Kassala,Radio,2\n'
    'Osman,0912000001,Sinkat,,3\n';

Future<void> _pump(WidgetTester tester, AppDatabase db, String csv,
    {Locale locale = const Locale('en'), double textScale = 1}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      importFilePickerProvider.overrideWithValue((title) async =>
          ('customers.csv', Uint8List.fromList(utf8.encode(csv)))),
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
      home: const CustomerImportScreen(),
    ),
  ));
  await tester.pump();
}

Future<void> _until(WidgetTester tester, Finder f) async {
  for (var n = 0; n < 200 && f.evaluate().isEmpty; n++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(f, findsWidgets);
}

Future<void> _dispose(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(db.close);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  void size(WidgetTester tester, Size s) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = s;
    addTearDown(tester.view.reset);
  }

  testWidgets('choose, check, import, undo', (tester) async {
    size(tester, const Size(400, 1400));
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, _file);
    await tester.tap(find.text('Choose Excel file'));
    await _until(tester, find.text('Import 2 customers'));
    expect(find.text('New · 2'), findsOneWidget);
    expect(find.text('Check · 1'), findsOneWidget);
    expect(find.textContaining('Radio'), findsOneWidget);
    expect(find.text('Columns: 4 of 5 matched'), findsOneWidget);

    await tester.tap(find.text('Check · 1'));
    await tester.pump();
    expect(find.textContaining('Repeats row 2'), findsOneWidget);
    await tester.tap(find.text('Osman'));
    await tester.pump();
    await tester.tap(find.text('Import 3 customers'));
    await _until(tester, find.text('3 customers added'));
    Future<int> count() async =>
        (await tester.runAsync(() => db.select(db.customers).get()))!.length;
    expect(await count(), 3);

    await tester.tap(find.text('Undo import'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Undo import'));
    await _until(tester, find.text('Import 3 customers'));
    expect(await count(), 0);
    await _dispose(tester, db);
  });

  testWidgets('unknown titles: the user picks the name column',
      (tester) async {
    size(tester, const Size(400, 1400));
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, 'Phone,City,Who\n0912000001,Suakin,Ali\n');
    await tester.tap(find.text('Choose Excel file'));
    await _until(
        tester, find.text('Choose which column has the customer name.'));
    final button = find.widgetWithText(FilledButton, 'Nothing to import');
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('column-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Customer Name').last);
    await tester.pumpAndSettle();
    expect(find.text('Import 1 customer'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('a wrong file shows why and keeps the screen', (tester) async {
    size(tester, const Size(400, 1400));
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, '%PDF\u0000');
    await tester.tap(find.text('Choose Excel file'));
    await _until(tester, find.textContaining('This is not an Excel file'));
    expect(find.text('Choose Excel file'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('Arabic, 320 dp wide, large text: nothing overflows',
      (tester) async {
    size(tester, const Size(320, 640));
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, _file,
        locale: const Locale('ar'), textScale: 1.3);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('اختر ملف Excel'), -100,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر ملف Excel'));
    await _until(tester, find.text('استيراد عميلين'));
    await tester.tap(find.textContaining('الأعمدة'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 4; i++) {
      await tester.drag(
          find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await _dispose(tester, db);
  });
}
