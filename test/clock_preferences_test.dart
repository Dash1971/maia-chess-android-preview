import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/src/lichess/widgets/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/launch_game.dart' show TestClock;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
    await ActiveSessionStore.clear();
  });
  tearDown(() async {
    await ActiveSessionStore.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  Finder setting() => find.byKey(const ValueKey('clock-tenths-setting'));
  Future<void> openSettings(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const GamePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('home-settings-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(setting());
  }

  ClockTenths? selection(WidgetTester tester) => tester
      .widget<DropdownButtonFormField<ClockTenths>>(setting())
      .initialValue;

  testWidgets(
    'tenths choice persists across pages and resets to the upstream default',
    (tester) async {
      SharedPreferences.setMockInitialValues({'clockTenths': 'always'});
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await openSettings(tester);
      expect(selection(tester), ClockTenths.always);
      await tester.tap(setting());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Never').last);
      await tester.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getString('clockTenths'),
        'never',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await openSettings(tester);
      expect(selection(tester), ClockTenths.never);
      await tester.ensureVisible(
        find.byKey(const ValueKey('reset-settings-defaults')),
      );
      await tester.tap(find.byKey(const ValueKey('reset-settings-defaults')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm-reset-settings')));
      await tester.pumpAndSettle();
      expect(
        (await SharedPreferences.getInstance()).getString('clockTenths'),
        'lessThan10s',
      );
      await tester.ensureVisible(setting());
      expect(selection(tester), ClockTenths.lessThan10s);
    },
  );

  for (final invalid in ['unknown', 42]) {
    testWidgets('invalid tenths preference falls back safely: $invalid', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'clockTenths': invalid});
      await openSettings(tester);
      expect(selection(tester), ClockTenths.lessThan10s);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('temporary inactivity keeps the live subsecond clock billing', (
    tester,
  ) async {
    await ActiveSessionStore.save({
      'type': 'game',
      'recentState': 'incomplete',
      'pgn': '1. e4 e5 *',
      'timePreset': 'blitz',
      'whiteMillis': 950,
      'blackMillis': 180000,
      'clockPaused': true,
    });
    await tester.pumpWidget(
      MaterialApp(home: GamePage(clockFactory: () => TestClock(0))),
    );
    await tester.pumpAndSettle();
    addTearDown(() {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    final finder = find.descendant(
      of: find.byKey(const ValueKey('white-clock')),
      matching: find.byType(Clock),
    );
    expect(tester.widget<Clock>(finder).active, isTrue);
    expect(
      tester
          .widget<Text>(
            find.descendant(of: finder, matching: find.byType(Text)),
          )
          .textSpan!
          .toPlainText(),
      '0:00.9',
    );
    expect((await ActiveSessionStore.load())!['whiteMillis'], 950);
    await tester.pumpWidget(const SizedBox.shrink());
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  });

  testWidgets('live clock displays each tenth without skipping readings', (
    tester,
  ) async {
    final watch = TestClock(0);
    await ActiveSessionStore.save({
      'type': 'game',
      'recentState': 'incomplete',
      'pgn': '1. e4 e5 *',
      'timePreset': 'blitz',
      'whiteMillis': 1500,
      'blackMillis': 180000,
      'clockPaused': true,
    });
    await tester.pumpWidget(
      MaterialApp(home: GamePage(clockFactory: () => watch)),
    );
    await tester.pumpAndSettle();
    final display = find.descendant(
      of: find.byKey(const ValueKey('white-clock')),
      matching: find.byType(Clock),
    );
    for (final elapsed in [100, 200, 300]) {
      // Each reset-aware watch interval represents another 100 ms.
      watch.milliseconds = 100;
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        tester.widget<Clock>(display).timeLeft.inMilliseconds,
        1500 - elapsed,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final locale in [const Locale('ja'), const Locale('de')]) {
    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      testWidgets(
        'clock choice is readable and selectable at 200%: $locale $size',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await openSettings(tester, locale: locale, scale: 2);
          final labels = AppLocalizations.of(tester.element(setting()))!;
          await tester.tap(setting());
          await tester.pumpAndSettle();
          await tester.tap(find.text(labels.never).last);
          await tester.pumpAndSettle();
          expect(
            (await SharedPreferences.getInstance()).getString('clockTenths'),
            'never',
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
