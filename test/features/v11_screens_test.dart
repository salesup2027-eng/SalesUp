import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/reminders.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/core/widgets.dart';
import 'package:salesup/data/daos/lookups_dao.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/customers/ui/customer_form_screen.dart';
import 'package:salesup/features/reminders/ui/reminder_form_screen.dart';
import 'package:salesup/features/reminders/ui/reminders_screen.dart';
import 'package:salesup/features/settings/ui/lookup_list_screen.dart';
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

  testWidgets('customer form: sections, classification chips, phone required',
      (tester) async {
    _tall(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, const CustomerFormScreen(),
        readyWhen: find.byType(SaveBar));
    expect(find.text('Basic details'), findsOneWidget);
    expect(find.text('Registration date'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Class A'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Prospect'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Closing deal'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Regular customer'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Gensets'), findsOneWidget);
    expect(find.text('Credit limit'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Customer name *'), 'New One');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter at least one phone number'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('customer form: Arabic, 320 dp, large text, no overflow',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, const CustomerFormScreen(),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(SaveBar));
    expect(tester.takeException(), isNull);
    expect(find.text('البيانات الأساسية'), findsOneWidget);
    await _scrollAll(tester);
    await _dispose(tester, db);
  });

  testWidgets('payment reminder form: amount required, currency, alerts',
      (tester) async {
    _tall(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, const ReminderFormScreen(kindCode: 'PAYMENT'),
        readyWhen: find.byType(SaveBar));
    expect(find.text('New reminder'), findsOneWidget);
    expect(find.text('Amount *'), findsOneWidget);
    expect(find.text('SDG'), findsOneWidget);
    final dayBefore = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, '1 day before'));
    expect(dayBefore.selected, isTrue);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('reminder form: Arabic, 320 dp, large text, no overflow',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db, const ReminderFormScreen(kindCode: 'MEETING'),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(SaveBar));
    expect(tester.takeException(), isNull);
    expect(find.text('تذكير جديد'), findsOneWidget);
    await _scrollAll(tester);
    await _dispose(tester, db);
  });

  testWidgets('reminders screen lists reminders with totals (Arabic too)',
      (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      final dao = RemindersDao(db);
      await dao.insert(const ReminderDraft(
          kind: ReminderKind.payment,
          dueDate: '2026-12-14',
          dueTime: '09:00',
          title: 'Instalment 2',
          amount: 250000,
          currency: 'SDG'));
      await dao.insert(const ReminderDraft(
          kind: ReminderKind.meeting,
          dueDate: '2026-12-16',
          dueTime: '11:00',
          title: 'Site visit',
          location: 'Port Sudan'));
    });
    await _pump(tester, db, const RemindersScreen(),
        locale: const Locale('ar'),
        textScale: 1.3,
        readyWhen: find.byType(ListTile));
    expect(tester.takeException(), isNull);
    expect(find.text('التذكيرات'), findsOneWidget);
    expect(find.textContaining('Instalment 2'), findsWidgets);
    expect(find.textContaining('Site visit'), findsWidgets);
    expect(find.textContaining('دفعة واحدة متأخرة'), findsOneWidget);
    await _dispose(tester, db);
  });

  testWidgets('settings list editor shows the class list', (tester) async {
    _narrow(tester);
    final db = AppDatabase(NativeDatabase.memory());
    await _pump(tester, db,
        const LookupListScreen(type: LookupTypes.customerClass),
        readyWhen: find.text('Class A'));
    expect(find.text('Class A'), findsOneWidget);
    expect(find.text('Class C'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    await _dispose(tester, db);
  });
}
