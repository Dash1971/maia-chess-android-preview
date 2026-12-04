import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/widgets/clock.dart';

import 'drill_board_interaction_test.dart' show DrillBoardFixture;
import 'drill_gamepage_parity_test.dart' show action, menu;
import 'endgame_drill_controller_test.dart' show policy;
import 'fixtures/immediate_maia_preferences.dart';
import 'fixtures/launch_game.dart';
import 'fixtures/pump_io.dart';

class ManualWatch extends Stopwatch {
  Duration time = Duration.zero;
  @override
  Duration get elapsed => time;
  @override
  int get elapsedMilliseconds => time.inMilliseconds;
  @override
  void reset() {
    time = Duration.zero;
  }
}

List<int> pair(ClockSnapshot clock) => [clock.whiteMillis, clock.blackMillis];

(LocalGameClock, ManualWatch) _timedClock({
  int whiteMillis = 5000,
  int blackMillis = 7000,
  int incrementMillis = 2000,
  Side turn = Side.white,
  void Function(Side)? onFlag,
}) {
  final watch = ManualWatch();
  final clock = LocalGameClock(
    clockFactory: () => watch,
    onFlag: onFlag ?? (_) => fail('flag'),
  );
  clock.setupClock(
    whiteMillis: whiteMillis,
    blackMillis: blackMillis,
    incrementMillis: incrementMillis,
    enabled: true,
    turn: turn,
    paused: false,
    activated: true,
  );
  return (clock, watch);
}

Future<TestClock> _ordinaryGame(
  WidgetTester tester, {
  int whiteMillis = 5000,
  bool routes = false,
}) async {
  lifecycle(tester, AppLifecycleState.resumed);
  final watch = TestClock(0);
  await ActiveSessionStore.save(
    gameRecord(pgn: '1. e4 e5 *', white: whiteMillis, black: 7000),
  );
  await tester.pumpWidget(
    MaterialApp(
      navigatorObservers: routes ? [maiaRouteObserver] : [],
      home: GamePage(
        clockFactory: () => watch,
        reviewEvaluator: (_) async => const StockfishReview(0, ''),
        maiaEvaluator: (positions, _) async =>
            policy(uci: 'b8c6', fen: positions.last),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return watch;
}

Future<void> _backgroundAndReturn(WidgetTester tester) async {
  lifecycle(tester, AppLifecycleState.paused);
  await tester.pump();
  lifecycle(tester, AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  group('Local clock contracts', _kernelCases);
  group('Game clock lifecycle', _lifecycleCases);
}

void _kernelCases() {
  for (final (penalty, expected) in [(null, 5500), (100, 5700)]) {
    testWidgets('premove charge $penalty after ticks and a paused interval', (
      tester,
    ) async {
      final (clock, watch) = _timedClock();
      watch.time = const Duration(milliseconds: 1000);
      await tester.pump(const Duration(milliseconds: 100));
      watch.time = const Duration(milliseconds: 200);
      clock.pause();
      expect(pair(clock.value), [3800, 7000]);
      clock.resume(Side.white);
      watch.time = const Duration(milliseconds: 300);
      expect(
        clock.switchSide(
          newSideToMove: Side.black,
          premoveChargeMillis: penalty,
        ),
        isTrue,
      );
      expect(pair(clock.committedSnapshot), [expected, 7000]);
      clock.dispose();
    });
  }

  for (final allowance in [99, 100, 101]) {
    testWidgets(
      'fixed premove boundary $allowance ms is checked before elapsed flag',
      (tester) async {
        final flags = <Side>[];
        final (clock, watch) = _timedClock(
          whiteMillis: allowance,
          onFlag: flags.add,
        );
        watch.time = const Duration(seconds: 5);
        expect(
          clock.switchSide(newSideToMove: Side.black, premoveChargeMillis: 100),
          allowance > 100,
        );
        expect(pair(clock.committedSnapshot), [
          allowance > 100 ? 2001 : 0,
          7000,
        ]);
        expect(flags, allowance > 100 ? isEmpty : [Side.white]);
        clock.dispose();
      },
    );
  }

  testWidgets(
    'fixed premove refunds earlier ticks but cannot revive an existing flag',
    (tester) async {
      final flags = <Side>[];
      final (clock, watch) = _timedClock(onFlag: flags.add);
      watch.time = const Duration(milliseconds: 1200);
      await tester.pump(const Duration(milliseconds: 100));
      watch.time = const Duration(seconds: 10);
      expect(
        clock.switchSide(newSideToMove: Side.black, premoveChargeMillis: 100),
        isTrue,
      );
      expect(pair(clock.committedSnapshot), [6900, 7000]);
      watch.time = const Duration(seconds: 7);
      await tester.pump(const Duration(milliseconds: 100));
      expect(flags, [Side.black]);
      expect(
        clock.switchSide(newSideToMove: Side.white, premoveChargeMillis: 100),
        isFalse,
      );
      expect(flags, [Side.black]);
      clock.dispose();
    },
  );

  testWidgets('pause flushes the fraction of a tick and flags at zero', (
    tester,
  ) async {
    final flags = <Side>[];
    final (clock, watch) = _timedClock(
      whiteMillis: 7000,
      blackMillis: 5000,
      incrementMillis: 0,
      turn: Side.black,
      onFlag: flags.add,
    );
    watch.time = const Duration(milliseconds: 5000);
    clock.pause();
    expect(pair(clock.value), [7000, 0]);
    expect(flags, [Side.black]);
    expect(clock.value.activeClock, isNull);
    clock.resume(Side.black);
    expect(flags, [Side.black]);
    clock.dispose();
  });
}

final resumeDrill = find.byKey(const ValueKey('drill-resume-clock'));
Duration whiteTime(WidgetTester tester) => tester
    .widget<Clock>(
      find.descendant(
        of: find.byKey(const ValueKey('white-clock')),
        matching: find.byType(Clock),
      ),
    )
    .timeLeft;
bool noActiveClock(WidgetTester tester) =>
    tester.widgetList<Clock>(find.byType(Clock)).every((c) => !c.active);
void lifecycle(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.handleAppLifecycleStateChanged(state);

void _lifecycleCases() {
  setUp(() {
    setImmediateMaiaPreferences({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null),
  );

  for (final (state, initial, elapsed) in [
    (AppLifecycleState.inactive, 5000, 1200),
    (AppLifecycleState.hidden, 5000, 1200),
    (AppLifecycleState.inactive, 950, 0),
  ]) {
    testWidgets(
      'ordinary $state suppresses input without free clock time ($initial ms)',
      (tester) async {
        final watch = await _ordinaryGame(tester, whiteMillis: initial);
        lifecycle(tester, state);
        expect(boardOf(tester).controller.game.playerSide.name, 'none');
        if (initial == 950) {
          final clock = find.descendant(
            of: find.byKey(const ValueKey('white-clock')),
            matching: find.byType(Clock),
          );
          expect(tester.widget<Clock>(clock).active, isTrue);
          expect(
            tester
                .widget<Text>(
                  find.descendant(of: clock, matching: find.byType(Text)),
                )
                .textSpan!
                .toPlainText(),
            '0:00.9',
          );
          expect((await ActiveSessionStore.load())!['whiteMillis'], 950);
        }
        watch.milliseconds = elapsed;
        await tester.pump(const Duration(milliseconds: 100));
        lifecycle(tester, AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(whiteTime(tester), Duration(milliseconds: initial - elapsed));
        expect(watch.isRunning, true);
        expect(boardOf(tester).controller.game.playerSide.name, 'white');
        await disposeGame(tester);
      },
    );
  }

  testWidgets(
    'ordinary popup menu and Flip keep billing the same active turn',
    (tester) async {
      final watch = await _ordinaryGame(tester, routes: true);
      await menu(tester);
      watch.milliseconds = 1200;
      await tester.pump(const Duration(milliseconds: 100));
      expect(watch.isRunning, true);
      expect(whiteTime(tester), const Duration(milliseconds: 3800));
      final strings = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.tap(find.text(strings.flipBoard));
      await tester.pumpAndSettle();
      expect(whiteTime(tester), const Duration(milliseconds: 3800));
      expect(watch.isRunning, true);
      expect(boardOf(tester).orientation.name, 'black');
      await disposeGame(tester);
    },
  );

  testWidgets(
    'ordinary real background freezes and foreground resumes its pair',
    (tester) async {
      final watch = await _ordinaryGame(tester);
      watch.milliseconds = 1234;
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      expect(watch.isRunning, false);
      watch.milliseconds = 900000;
      await tester.pump(const Duration(seconds: 2));
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(whiteTime(tester), const Duration(milliseconds: 3766));
      expect(watch.isRunning, true);
      expect(resumeDrill, findsNothing);
      await disposeGame(tester);
    },
  );

  for (final external in [false, true]) {
    testWidgets(
      'ordinary covered route resumes on Back, external PGN=$external',
      (tester) async {
        var incoming = false, bridgeReady = false;
        if (external) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, (call) async {
                if (call.method == 'getPendingPgn') {
                  bridgeReady = true;
                  if (incoming) {
                    incoming = false;
                    return '1. d4 d5 *';
                  }
                }
                return null;
              });
        }
        final watch = await _ordinaryGame(tester, routes: true);
        if (external) await pumpUntil(tester, () => bridgeReady);
        watch.milliseconds = 1234;
        final navigator = Navigator.of(tester.element(find.byType(GamePage)));
        if (external) {
          lifecycle(tester, AppLifecycleState.paused);
          incoming = true;
          unawaited(
            tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              maiaEngineChannel.name,
              maiaEngineChannel.codec.encodeMethodCall(
                const MethodCall('pgnReceived'),
              ),
              (_) {},
            ),
          );
          await pumpUntil(tester, () {
            tester.binding.scheduleForcedFrame();
            return find.byType(AnalysisBoardPage).evaluate().isNotEmpty;
          });
          lifecycle(tester, AppLifecycleState.resumed);
        } else {
          navigator.push<void>(
            MaterialPageRoute(
              builder: (_) => const Scaffold(body: Text('Covered')),
            ),
          );
        }
        await tester.pumpAndSettle();
        watch.milliseconds = 900000;
        navigator.pop();
        await tester.pumpAndSettle();
        expect(whiteTime(tester), const Duration(milliseconds: 3766));
        expect(watch.isRunning, true);
        expect(boardOf(tester).controller.game.playerSide.name, 'white');
        await queueMove(tester, 'g1f3');
        await tester.pumpAndSettle();
        expect(
          boardOf(tester).controller.game.fen,
          AnalysisSession.fromPgn('1. e4 e5 2. Nf3 Nc6 *').positions.last,
        );
        await disposeGame(tester);
      },
    );
  }

  for (final played in [false, true]) {
    testWidgets(
      'drill background requires Resume and preserves activation played=$played',
      (tester) async {
        lifecycle(tester, AppLifecycleState.resumed);
        final f = DrillBoardFixture(white: true, increment: 2);
        await f.mount(tester, const Size(390, 844));
        if (played) {
          await f.move(tester, 'd3d4');
          await f.reply(tester, 'a7a6');
        }
        f.watches.first.millis = 1200;
        await _backgroundAndReturn(tester);
        expect(resumeDrill, findsOneWidget);
        expect(noActiveClock(tester), true);
        expect(f.controller.clockActivated, played);
        expect(f.controller.remainingMillis, played ? 30800 : 30000);
        expect(f.controller.maiaRemainingMillis, played ? 62000 : 60000);
        expect(boardOf(tester).controller.game.playerSide.name, 'none');
        f.watches.first.millis = 900000;
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(resumeDrill);
        await tester.pumpAndSettle();
        expect(resumeDrill, findsNothing);
        expect(f.controller.clockActivated, played);
        expect(f.controller.remainingMillis, played ? 30800 : 30000);
        if (!played) {
          expect(noActiveClock(tester), true);
          expect(find.text('Move to start'), findsOneWidget);
          await f.move(tester, 'd3d4');
          expect(f.controller.remainingMillis, 32000);
        } else {
          expect(noActiveClock(tester), false);
        }
        await f.close(tester);
      },
    );
  }

  testWidgets(
    'drill menu completion cannot clear a background Resume requirement',
    (tester) async {
      lifecycle(tester, AppLifecycleState.resumed);
      final f = DrillBoardFixture(white: true);
      await f.mount(tester, const Size(390, 844));
      await f.move(tester, 'd3d4');
      await menu(tester);
      lifecycle(tester, AppLifecycleState.paused);
      f.maia.reply('a7a6');
      await tester.pump();
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(resumeDrill, findsOneWidget);
      expect(noActiveClock(tester), true);
      expect(f.controller.moves, ['d3d4']);
      expect(f.maia.requests, hasLength(1));
      await tester.tap(resumeDrill);
      await tester.pumpAndSettle();
      expect(f.maia.requests, hasLength(2));
      await f.reply(tester, 'a7a6');
      expect(f.controller.moves, ['d3d4', 'a7a6']);
      await f.close(tester);
    },
  );

  testWidgets(
    'Review return cannot clear a drill background Resume requirement',
    (tester) async {
      lifecycle(tester, AppLifecycleState.resumed);
      final f = DrillBoardFixture(white: true);
      await f.mount(tester, const Size(390, 844));
      await f.move(tester, 'd3d4');
      await f.reply(tester, 'a7a6');
      await action(
        tester,
        AppLocalizations.of(tester.element(find.byType(GamePage)))!
            .analysisBoard,
      );
      expect(find.byType(ReviewPage), findsOneWidget);
      await _backgroundAndReturn(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(resumeDrill, findsOneWidget);
      expect(noActiveClock(tester), true);
      await tester.tap(resumeDrill);
      await tester.pumpAndSettle();
      expect(noActiveClock(tester), false);
      await f.close(tester);
    },
  );

  testWidgets('drill preparation completed in background keeps the new latch', (
    tester,
  ) async {
    lifecycle(tester, AppLifecycleState.resumed);
    final f = DrillBoardFixture(white: true);
    await f.mount(tester, const Size(390, 844));
    await f.move(tester, 'd3d4');
    await f.reply(tester, 'a7a6');
    final old = f.controller.attemptId;
    await action(tester, 'New position');
    expect(f.controller.busy, true);
    lifecycle(tester, AppLifecycleState.paused);
    f.maia.requests.last.$2.complete(policy());
    await tester.pump();
    await tester.pump();
    lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(f.controller.attemptId, isNot(old));
    expect(f.controller.moves, isEmpty);
    expect(f.controller.clockActivated, false);
    expect(resumeDrill, findsOneWidget);
    expect(noActiveClock(tester), true);
    await tester.tap(resumeDrill);
    await tester.pumpAndSettle();
    expect(find.text('Move to start'), findsOneWidget);
    expect(noActiveClock(tester), true);
    await f.close(tester);
  });

  testWidgets(
    'backgrounded failed drill retains Retry as its explicit resume',
    (tester) async {
      lifecycle(tester, AppLifecycleState.resumed);
      final f = DrillBoardFixture(white: true);
      await f.mount(tester, const Size(390, 844));
      await f.move(tester, 'd3d4');
      f.maia.requests.last.$2.completeError(StateError('inference failure'));
      await tester.pumpAndSettle();
      await _backgroundAndReturn(tester);
      expect(resumeDrill, findsNothing);
      expect(noActiveClock(tester), true);
      expect(f.maia.requests, hasLength(1));
      await tester.tap(find.widgetWithText(TextButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(f.maia.requests, hasLength(2));
      await f.reply(tester, 'a7a6');
      expect(f.controller.moves, ['d3d4', 'a7a6']);
      await f.close(tester);
    },
  );

  testWidgets('finished drill never shows Resume after backgrounding', (
    tester,
  ) async {
    lifecycle(tester, AppLifecycleState.resumed);
    final f = DrillBoardFixture(white: true);
    await f.mount(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('quick-resign-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Resign'));
    await tester.pumpAndSettle();
    final result = f.controller.result;
    expect(result, '0-1');
    await _backgroundAndReturn(tester);
    expect(resumeDrill, findsNothing);
    expect(noActiveClock(tester), true);
    expect(f.controller.result, result);
    await tester.pump(const Duration(milliseconds: 1600));
    final strings = AppLocalizations.of(tester.element(find.byType(GamePage)))!;
    await tester.tap(
      find.widgetWithText(FilledButton, strings.drillNewPosition),
    );
    await tester.pumpAndSettle();
    expect(f.controller.busy, true);
    lifecycle(tester, AppLifecycleState.paused);
    f.maia.requests.last.$2.complete(policy());
    await tester.pump();
    await tester.pump();
    lifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(f.controller.result, isNull);
    expect(f.controller.clockActivated, false);
    expect(resumeDrill, findsOneWidget);
    expect(noActiveClock(tester), true);
    await tester.tap(resumeDrill);
    await tester.pumpAndSettle();
    expect(find.text('Move to start'), findsOneWidget);
    await f.close(tester);
  });
  for (final locale in AppLocalizations.supportedLocales) {
    for (final size in [const Size(320, 568), const Size(844, 390)]) {
      testWidgets('drill Resume is reachable $locale $size at 200%', (
        tester,
      ) async {
        lifecycle(tester, AppLifecycleState.resumed);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final f = DrillBoardFixture(white: true);
        await f.mount(tester, size, locale: locale);
        await _backgroundAndReturn(tester);
        expect(resumeDrill, findsOneWidget);
        final strings = AppLocalizations.of(
          tester.element(find.byType(GamePage)),
        )!;
        expect(
          find.descendant(
            of: resumeDrill,
            matching: find.text(strings.drillResume),
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(resumeDrill);
        await tester.pumpAndSettle();
        expect(resumeDrill.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(resumeDrill);
        await tester.pumpAndSettle();
        expect(resumeDrill, findsNothing);
        expect(f.controller.clockActivated, false);
        await f.close(tester);
      });
    }
  }
}
