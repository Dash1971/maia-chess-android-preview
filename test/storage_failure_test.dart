import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:dartchess/dartchess.dart' as dc;

import 'fixtures/launch_game.dart';
import 'fixtures/widget_actions.dart';
import 'fixtures/view.dart';
import 'fixtures/pump_io.dart';
import 'fixtures/immediate_maia_preferences.dart';

import 'package:maia_chess/main.dart';

void main() {
  for (final home in [false, true]) {
    testWidgets(
      'failed ${home ? 'Home' : 'Analysis'} handoff stays playable, warns once, and saves recover',
      (tester) async {
        setTestView(tester, const Size(800, 1000));
        setImmediateMaiaPreferences({});
        final directory = await tester.runAsync(
          () => Directory.systemTemp.createTemp('maia-live-save-'),
        );
        final store = SessionRepository.forTesting(directory!);
        ActiveSessionStore.setTestRepository(store);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, null);
          await directory.delete(recursive: true);
        });
        await tester.runAsync(
          () => store.save(
            gameRecord(pgn: '1. e4 e5 *', white: 60000, black: 60000),
          ),
        );
        final maia = ControlledMaia(), clock = TestClock(0);
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [maiaRouteObserver],
            home: GamePage(maiaEvaluator: maia.call, clockFactory: () => clock),
          ),
        );
        await tester.pumpAndSettle();
        await tester.openRecentGame();
        await waitForGameBoard(tester);
        final obstruction = Directory('${directory.path}/active.json.pending');
        const storageWarning =
            'Could not access saved-game storage. Please try again.';
        Finder handoffWarning() => home
            ? find.text(storageWarning)
            : find.textContaining('Could not save the game.');
        Future<void> handoff() async {
          if (home) {
            await tester.tap(find.byKey(const ValueKey('game-home-button')));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
          } else {
            await tester.tap(find.byKey(const ValueKey('game-actions-menu')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Analysis Board'));
          }
          await tester.pump();
        }

        await tester.runAsync(() => obstruction.create());
        await handoff();
        await pumpUntil(tester, () => handoffWarning().evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPage), findsNothing);
        expect(
          clock.isRunning,
          false,
        ); // Restored clock waits for the next move.
        expect(tester.takeException(), isNull);
        if (find.byTooltip('Close').evaluate().isNotEmpty) {
          await tester.tap(find.byTooltip('Close'));
        }
        await tester.pumpAndSettle();
        boardOf(tester).onMove!(dc.NormalMove.fromUci('g1f3'));
        await pumpUntil(tester, () => maia.requests.isNotEmpty);
        expect(
          boardOf(tester).controller.fen,
          AnalysisSession.fromPgn('1. e4 e5 2. Nf3 *').positions.last,
        );
        if (home) {
          await pumpUntil(
            tester,
            () => find.byTooltip('Close').evaluate().isNotEmpty,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
        }
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(find.textContaining('Could not save the game.'), findsNothing);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await handoff();
        await pumpUntil(
          tester,
          () => handoffWarning().evaluate().isNotEmpty && clock.isRunning,
        );
        expect(handoffWarning(), findsOneWidget);
        await tester.pumpAndSettle();
        if (find.byTooltip('Close').evaluate().isNotEmpty) {
          await tester.tap(find.byTooltip('Close'));
        }
        await tester.pumpAndSettle();
        expect(
          (await pumpIo(
            tester,
            () => SessionRepository.forTesting(directory).load(),
          ))!['pgn'],
          isNot(contains('Nf3')),
        );
        await tester.runAsync(() => obstruction.delete());
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        maia.reply('b8c6');
        await pumpUntil(
          tester,
          () =>
              boardOf(tester).controller.fen ==
              AnalysisSession.fromPgn('1. e4 e5 2. Nf3 Nc6 *').positions.last,
        );
        final saved = await pumpIo(tester, store.load);
        expect(AnalysisSession.fromPgn(saved!['pgn'] as String).sanMoves, [
          'e4',
          'e5',
          'Nf3',
          'Nc6',
        ]);
        expect(find.text(storageWarning), findsNothing);
        await tester.runAsync(() => obstruction.create());
        if (home) {
          await handoff();
          await pumpUntil(
            tester,
            () => handoffWarning().evaluate().isNotEmpty && clock.isRunning,
          );
          await tester.runAsync(() => obstruction.delete());
          await handoff();
          await pumpUntil(
            tester,
            () => find.text('Play').evaluate().isNotEmpty,
          );
          expect(find.text(storageWarning), findsNothing);
          expect(
            (await pumpIo(tester, store.recent)).single.data['pgn'],
            saved['pgn'],
          );
        } else {
          boardOf(tester).onMove!(dc.NormalMove.fromUci('f1b5'));
          await pumpUntil(
            tester,
            () => find
                .textContaining('Could not save the game.')
                .evaluate()
                .isNotEmpty,
          );
          expect(
            find.textContaining('Could not save the game.'),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
        await disposeGame(tester);
      },
    );
  }

  test(
    'failed archive open does not change the active game identity',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'maia-open-failure-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = SessionRepository(directory);
      await store.save({'type': 'game', 'pgn': '1. e4 *'});
      final firstId = (await store.recent()).single.id;
      await store.startNew();
      await store.save({'type': 'game', 'pgn': '1. d4 *'});
      final secondId = (await store.recent()).first.id;
      expect(secondId, isNot(firstId));
      await store.open(firstId);
      final obstruction = Directory('${directory.path}/active.json.pending');
      await obstruction.create();
      await expectLater(
        store.open(secondId),
        throwsA(isA<FileSystemException>()),
      );
      await obstruction.delete();
      expect((await SessionRepository(directory).load())!['pgn'], '1. e4 *');
      // Loading in a different repository must not be needed to repair the live
      // repository's identity after a failed open. Resume the original game.
      await store.save({'type': 'game', 'pgn': '1. e4 e5 *'});
      final recent = await store.recent();
      expect(
        recent.singleWhere((game) => game.id == firstId).data['pgn'],
        '1. e4 e5 *',
      );
      expect(
        recent.singleWhere((game) => game.id == secondId).data['pgn'],
        '1. d4 *',
      );
    },
  );

  test(
    'failed checkpoint write preserves the last save and the queue recovers',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'maia-write-failure-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = SessionRepository(directory);
      await store.save({'type': 'game', 'pgn': '1. e4 *'});
      ActiveSessionStore.setTestRepository(store);
      addTearDown(() => ActiveSessionStore.setTestRepository(null));
      final controller = GameController(clockFactory: () => TestClock(0));
      addTearDown(controller.dispose);
      await controller.restoreGameRecord(
        gameRecord(pgn: '1. e4 *'),
        paused: true,
      );

      final obstruction = Directory('${directory.path}/active.json.pending');
      await obstruction.create();
      await expectLater(
        store.save({'type': 'game', 'pgn': '1. d4 *'}),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        controller.goHome(),
        throwsA(isA<FileSystemException>()),
      );
      expect(controller.clock.paused, isFalse);
      expect(controller.clock.activeClock, isNull);
      expect(controller.sanMoves, ['e4']);
      expect((await SessionRepository(directory).load())!['pgn'], '1. e4 *');
      await obstruction.delete();
      await store.save({'type': 'game', 'pgn': '1. e4 e5 *'});
      expect((await SessionRepository(directory).load())!['pgn'], '1. e4 e5 *');
    },
  );

  test(
    'large archives remain sorted, reopenable, and deletable after restart',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'maia-archive-scale-',
      );
      addTearDown(() => directory.delete(recursive: true));
      await Directory('${directory.path}/games').create();
      for (var i = 0; i < 1000; i++) {
        await File('${directory.path}/games/game-$i.json').writeAsString(
          jsonEncode({
            'version': 1,
            'id': 'game-$i',
            'updatedAt': DateTime.utc(2026)
                .add(Duration(minutes: i))
                .toIso8601String(),
            'data': {
              'type': 'game',
              'elo': i,
              'playerIsWhite': i.isEven,
              'pgn': '[Event "Game $i"]\n[Result "*"]\n\n1. e4 *',
            },
          }),
        );
      }
      final store = SessionRepository(directory);
      final watch = Stopwatch()..start();
      final recent = await store.recent();
      watch.stop();
      expect(recent, hasLength(1000));
      expect(recent.first.title, 'Maia 999 — Player');
      expect(recent.last.title, 'Player — Maia 0');
      expect((await store.open('game-450'))!['pgn'], contains('Game 450'));
      await store.deleteMany(['game-999', 'game-450', 'game-0']);
      final restarted = SessionRepository(directory);
      expect(await restarted.load(), isNull);
      final remaining = await restarted.recent();
      expect(remaining, hasLength(997));
      expect(remaining.map((e) => e.id), isNot(contains('game-450')));
      // Host observation, not a phone latency assertion.
      // ignore: avoid_print
      print('ARCHIVE: list 1000 games ${watch.elapsedMilliseconds} ms');
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
