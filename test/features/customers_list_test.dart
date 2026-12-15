import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/data/daos/customers_dao.dart';
import 'package:salesup/data/db/database.dart';
import 'package:salesup/data/providers.dart';
import 'package:salesup/features/customers/providers/customers_providers.dart';
import 'package:salesup/features/customers/ui/customers_list_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

Widget _app(List<CustomerListItem> items, {Locale locale = const Locale('en')}) {
  return ProviderScope(
    overrides: [
      customersListProvider.overrideWith((ref) => Stream.value(items)),
      todayProvider.overrideWithValue('2026-12-12'),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const CustomersListScreen(),
    ),
  );
}

Customer _customer(String code, String name) => Customer(
      id: code,
      createdAt: '2026-12-01T00:00:00Z',
      updatedAt: '2026-12-01T00:00:00Z',
      deviceId: 'test',
      code: code,
      name: name,
      phone: '+249912000001',
      company: 'Abu Hamad Gold Mining Co.',
    );

void main() {
  testWidgets('empty state', (tester) async {
    await tester.pumpWidget(_app(const []));
    await tester.pumpAndSettle();
    expect(find.text('Customers'), findsOneWidget);
    expect(find.textContaining('No customers yet'), findsOneWidget);
    expect(find.text('Add customer'), findsOneWidget);
  });

  testWidgets('shows customers with stats and overdue badge', (tester) async {
    await tester.pumpWidget(_app([
      CustomerListItem(
        customer: _customer('C-0001', 'Osman Hassan'),
        totalContacts: 2,
        lastContact: '2026-12-10',
        nextFollowUp: '2026-12-11',
      ),
      CustomerListItem(
        customer: _customer('C-0002', 'Fatima Ali'),
        nextFollowUp: '2026-12-16',
      ),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('Osman Hassan'), findsOneWidget);
    expect(find.text('Fatima Ali'), findsOneWidget);
    expect(find.text('OVERDUE'), findsOneWidget);
    expect(find.textContaining('2 contacts'), findsOneWidget);
    expect(find.textContaining('+249 912 000 001'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('action-call')), findsNWidgets(2));
    expect(find.byKey(const ValueKey('action-whatsapp')), findsNWidgets(2));
    expect(find.textContaining('Next 2026-12-11'), findsOneWidget);
  });

  testWidgets('Arabic is right-to-left', (tester) async {
    await tester.pumpWidget(_app(const [], locale: const Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.text('العملاء'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.byType(CustomersListScreen)));
    expect(dir, TextDirection.rtl);
  });
}
