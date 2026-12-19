import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/theme.dart';
import 'package:salesup/features/lock/app_lock.dart';
import 'package:salesup/features/lock/ui/lock_screen.dart';
import 'package:salesup/l10n/gen/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late MemoryLockStore store;
  late bool fingerprintOk;

  AppLock make() => AppLock(
        store: store,
        clock: () => now,
        biometricAuth: (_) async => fingerprintOk,
        biometricAvailable: () async => true,
      );

  setUp(() {
    now = DateTime(2026, 12, 19, 10);
    store = MemoryLockStore();
    fingerprintOk = false;
  });

  test('off by default; a PIN turns it on; opens locked next start', () async {
    final lock = make();
    await lock.load();
    expect(lock.enabled, isFalse);
    expect(lock.locked, isFalse);
    expect(() => lock.setPin('12'), throwsArgumentError);
    await lock.setPin('2468');
    expect(lock.enabled, isTrue);
    expect(lock.locked, isFalse);

    final next = make();
    await next.load();
    expect(next.locked, isTrue);
    expect(next.pinLength, 4);
    expect(await next.unlockWithPin('1111'), isFalse);
    expect(next.locked, isTrue);
    expect(await next.unlockWithPin('2468'), isTrue);
    expect(next.locked, isFalse);
  });

  test('locks only after the chosen time in the background', () async {
    final lock = make();
    await lock.load();
    await lock.setPin('2468');
    await lock.setTimeout(5);
    lock.wentToBackground();
    now = now.add(const Duration(minutes: 4));
    lock.onResumed();
    expect(lock.locked, isFalse);
    lock.wentToBackground();
    now = now.add(const Duration(minutes: 5));
    lock.onResumed();
    expect(lock.locked, isTrue);
  });

  test('share sheet / file picker do not lock the app', () async {
    final lock = make();
    await lock.load();
    await lock.setPin('2468');
    await lock.setTimeout(0);
    await lock.suppressWhile(() async {
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 3));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    });
    expect(lock.locked, isFalse);
  });

  test('five wrong PINs: wait 30 seconds', () async {
    final lock = make();
    await lock.load();
    await lock.setPin('2468');
    final again = make();
    await again.load();
    for (var i = 0; i < 5; i++) {
      await again.unlockWithPin('0000');
    }
    expect(again.waitUntil, isNotNull);
    expect(await again.unlockWithPin('2468'), isFalse);
    now = now.add(const Duration(seconds: 31));
    expect(await again.unlockWithPin('2468'), isTrue);
  });

  test('fingerprint unlocks; turning off needs nothing stored', () async {
    final lock = make();
    await lock.load();
    await lock.setPin('2468');
    final again = make();
    await again.load();
    expect(await again.unlockWithBiometric('x'), isFalse);
    fingerprintOk = true;
    expect(await again.unlockWithBiometric('x'), isTrue);
    await again.disable();
    expect(store.values, isNot(contains('salesup_lock_pin_v1')));
  });

  testWidgets('lock screen covers the app; the right PIN opens it (Arabic)',
      (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(640, 1280);
    addTearDown(tester.view.reset);
    final setup = make();
    await setup.load();
    await setup.setPin('2468');
    await setup.setBiometric(false);
    final lock = make();
    await lock.load();
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      theme: buildTheme(Brightness.light, arabic: true),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: AppLockGate(lock: lock, child: child!),
      ),
      home: const Scaffold(body: Text('SECRET DATA')),
    ));
    await tester.pump();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.text('أدخل رمز PIN'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (final d in ['1', '1', '1', '1']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    expect(find.text('رمز PIN خاطئ'), findsOneWidget);
    for (final d in ['2', '4', '6', '8']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    expect(find.byType(LockScreen), findsNothing);
    expect(find.text('SECRET DATA'), findsOneWidget);
  });
}
