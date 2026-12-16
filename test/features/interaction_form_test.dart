import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/followups/ui/interaction_form_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

Future<void> _pumpForm(WidgetTester tester, AppDatabase db,
    {Locale locale = const Locale('en'), double textScale = 1.0}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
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
      home: const InteractionFormScreen(),
    ),
  ));
  // The form loads settings and lookups from the database (real async).
  for (var n = 0; n < 50; n++) {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        find.byType(ChoiceChip).evaluate().isNotEmpty) {
      break;
    }
  }
}

Future<void> _dispose(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  // Let drift's stream queries shut down, then close the database.
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await db.close();
  });
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('new follow-up: defaults Phone Call, Open, chips, Save bar',
      (tester) async {
    // Tall screen so the whole form is built.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    await _pumpForm(tester, db);

    expect(find.text('New follow-up'), findsOneWidget);
    expect(find.text('Choose customer'), findsOneWidget);
    final phone = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Phone Call'));
    expect(phone.selected, isTrue);
    final open = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Open'));
    expect(open.selected, isTrue);
    expect(find.text('Dictate'), findsOneWidget);
    expect(find.text('AR'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);

    // Save without a customer shows the error and stays on the form.
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Choose a customer first'), findsOneWidget);

    await _dispose(tester, db);
  });

  testWidgets('Arabic, 320 dp wide, large text: form has no overflow',
      (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(640, 1280);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    await _pumpForm(tester, db, locale: const Locale('ar'), textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(find.text('متابعة جديدة'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await _dispose(tester, db);
  });
}
