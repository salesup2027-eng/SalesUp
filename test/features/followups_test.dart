import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/data/daos/interactions_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/followups/providers/followups_providers.dart';
import 'package:salesup/features/followups/ui/followups_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

InteractionListItem _item(
  int no,
  String name, {
  String? next,
  String status = 'OPEN',
  int voice = 0,
}) {
  return InteractionListItem(
    interaction: Interaction(
      id: 'i$no',
      createdAt: '2026-12-01T00:00:00Z',
      updatedAt: '2026-12-01T00:00:00Z',
      deviceId: 'test',
      logNo: no,
      customerId: 'c$no',
      occurredOn: '2026-12-10',
      occurredTime: '10:30',
      statusId: status,
      subject: 'Quotation for 250 kVA genset and ATS panel, delivery to site',
      nextFollowUp: next,
    ),
    customerName: name,
    customerCode: 'C-000$no',
    customerPhone: '+24991200000$no',
    typeCode: 'PHONE_CALL',
    typeEn: 'Phone Call',
    typeAr: 'مكالمة هاتفية',
    outcomeEn: 'Quotation Sent',
    outcomeAr: 'تم إرسال عرض سعر',
    statusCode: status,
    statusEn: status == 'CLOSED' ? 'Closed' : 'In Progress',
    statusAr: status == 'CLOSED' ? 'مغلق' : 'قيد التنفيذ',
    voiceNotes: voice,
  );
}

Widget _app(
  List<InteractionListItem> items, {
  Locale locale = const Locale('en'),
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      followUpListProvider.overrideWith((ref, bucket) => Stream.value(items)),
      queueCountsProvider.overrideWith(
        (ref) =>
            Stream.value(const QueueCounts(overdue: 2, today: 1, thisWeek: 4)),
      ),
      todayProvider.overrideWithValue('2026-12-15'),
    ],
    child: MaterialApp(
      locale: locale,
      theme: buildTheme(Brightness.light, arabic: locale.languageCode == 'ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const FollowUpsScreen(),
    ),
  );
}

void main() {
  testWidgets('empty overdue queue', (tester) async {
    await tester.pumpWidget(_app(const []));
    await tester.pumpAndSettle();
    expect(find.text('Nothing overdue. Well done.'), findsOneWidget);
    expect(find.text('Overdue (2)'), findsOneWidget);
    expect(find.text('Today (1)'), findsOneWidget);
  });

  testWidgets('rows show OVERDUE only for open, past follow-ups', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([
        _item(1, 'Osman Hassan', next: '2026-12-14', voice: 2),
        _item(2, 'Fatima Ali', next: '2026-12-14', status: 'CLOSED'),
        _item(3, 'Yousif Ibrahim', next: '2026-12-15'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Osman Hassan'), findsOneWidget);
    expect(find.text('OVERDUE'), findsOneWidget);
    expect(find.text('2 voice notes'), findsOneWidget);
    expect(find.textContaining('#1 · 2026-12-10 · Phone Call'), findsOneWidget);
    expect(find.byTooltip('Call'), findsNWidgets(3));
    expect(find.byTooltip('WhatsApp'), findsNWidgets(3));
  });

  testWidgets('Arabic, 320 dp wide, large text: no overflow, RTL', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(640, 1280);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        [
          _item(
            1,
            'شركة أبو حمد للتعدين والذهب المحدودة',
            next: '2026-12-01',
            voice: 1,
          ),
          _item(2, 'فاطمة علي', next: '2026-12-20'),
        ],
        locale: const Locale('ar'),
        textScale: 1.3,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('متأخر'), findsWidgets);
    final dir = Directionality.of(tester.element(find.byType(FollowUpsScreen)));
    expect(dir, TextDirection.rtl);
  });
}
