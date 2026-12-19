import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/export/workbook_export_sheet.dart';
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


void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('export sheet: options, English', (tester) async {
    _tall(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db,
        const Scaffold(body: WorkbookExportSheet(
            customerId: 'c1', customerName: 'Red Sea Trading')),
        readyWhen: find.text('Prospect'));
    expect(find.text('Export all data to Excel'), findsOneWidget);
    expect(find.text('All time'), findsOneWidget);
    expect(find.text('Only Red Sea Trading'), findsOneWidget);
    // One customer: status / class filters hidden until "All customers".
    expect(find.text('Prospect'), findsNothing);
    await tester.tap(find.text('All customers'));
    await tester.pump();
    expect(find.text('Prospect'), findsOneWidget);
    expect(find.text('Class A'), findsOneWidget);
    await tester.tap(find.text('This month'));
    await tester.pump();
    expect(find.textContaining('–'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('export sheet: Arabic, 320 dp, large text, no overflow',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db,
        const Scaffold(body: WorkbookExportSheet()),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.text('عميل محتمل'));
    expect(tester.takeException(), isNull);
    expect(find.text('تصدير كل البيانات إلى Excel'), findsOneWidget);
    await _scrollAll(tester);
    await _dispose(tester, db);
  });
}
