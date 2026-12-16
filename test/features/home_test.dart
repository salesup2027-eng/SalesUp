import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/data/repositories/settings_repository.dart';
import 'package:salesup/features/home/providers/home_providers.dart';
import 'package:salesup/features/home/ui/home_screen.dart';
import 'package:salesup/data/daos/reminders_dao.dart';
import 'package:salesup/features/reminders/providers/reminders_providers.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

Widget _home({
  Locale locale = const Locale('en'),
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      dashboardProvider.overrideWith((ref) => Stream.value(
            const DashboardCounts(
              totalCustomers: 128,
              newInPeriod: 7,
              overdue: 3,
              dueToday: 5,
              thisWeek: 12,
              dueInPeriod: 42,
            ),
          )),
      upNextProvider.overrideWith((ref) => Stream.value(const [])),
      settingsProvider.overrideWith(
          (ref) => Stream.value(AppSettingsData(const {'user_name': 'Ahmed'}))),
      todayProvider.overrideWithValue('2026-12-15'),
      minuteClockProvider.overrideWith(
          (ref) => Stream.value(DateTime.utc(2026, 12, 15, 10, 0))),
      reminderSummaryProvider.overrideWith((ref) => Stream.value(
            const ReminderSummary(
              overdue: 2,
              today: 4,
              upcoming: 6,
              upcomingPayments: 3,
              upcomingPaymentTotals: {'SDG': 1250000, 'USD': 2000},
              overduePayments: 1,
              overduePaymentTotals: {'SDG': 300000},
            ),
          )),
      nextRemindersProvider.overrideWith((ref) => Stream.value(const [])),
    ],
    child: MaterialApp(
      locale: locale,
      theme: buildTheme(Brightness.light,
          arabic: locale.languageCode == 'ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const HomeScreen(),
    ),
  );
}

void main() {
  testWidgets('shows dashboard counts', (tester) async {
    await tester.pumpWidget(_home());
    await tester.pumpAndSettle();
    expect(find.text('42'), findsOneWidget); // follow-ups due this month
    expect(find.text('Follow-ups due'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Welcome back, Ahmed'), findsOneWidget);
    // Reminders card: counts and payment totals.
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('3 payments due · \u20661,250,000 SDG\u2069 · \u20662,000 USD\u2069'),
        findsOneWidget);
    expect(find.text('1 payment overdue · \u2066300,000 SDG\u2069'),
        findsOneWidget);
    await tester.scrollUntilVisible(find.text('128 customers'), 300);
    expect(find.text('128 customers'), findsOneWidget);
  });

  testWidgets('Arabic, 320 dp wide, large text: no overflow, RTL',
      (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(640, 1280); // 320 x 640 dp
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_home(locale: const Locale('ar'), textScale: 1.3));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('متابعات مستحقة'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.byType(HomeScreen)));
    expect(dir, TextDirection.rtl);

    // Scroll to the end: the tiles must lay out without overflow too.
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
