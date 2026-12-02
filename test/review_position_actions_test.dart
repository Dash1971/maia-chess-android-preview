import 'support/legacy_tree_fixture.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/electronic_board.dart';

const _pgn =
    '[Result "1/2-1/2"]\n[Date "2001.02.03"]\n[White "Original"]\n[Black "Opponent"]\n\n'
    '1. e4 {Keep this note [%clk 0:04:59]} e5 '
    r'(1... c5 2. Nf3 (2. Nc3 $5) d6) 2. Nf3 Nc6 1/2-1/2';

enum _StartupStage { beforeIdentity, afterIdentity, saving }

class _HeldContinuationRepository extends SessionRepository {
  _HeldContinuationRepository(super.directory, this.stage, {this.fail = false});
  final _StartupStage stage;
  final bool fail;
  bool armed = false;
  int gameSaves = 0;
  final entered = Completer<void>();
  final release = Completer<void>();
  Future<void> hold() async {
    armed = false;
    entered.complete();
    await release.future;
    if (fail) {
      throw const FileSystemException('Synthetic child startup failure');
    }
  }

  @override
  Future<void> startNew({DateTime? gameStartedAt}) async {
    if (armed &&
        gameStartedAt != null &&
        stage == _StartupStage.beforeIdentity) {
      await hold();
    }
    await super.startNew(gameStartedAt: gameStartedAt);
    if (armed &&
        gameStartedAt != null &&
        stage == _StartupStage.afterIdentity) {
      await hold();
    }
  }

  @override
  Future<void> save(Map<String, dynamic> data) async {
    if (data['type'] == 'game') gameSaves++;
    if (armed && stage == _StartupStage.saving && data['type'] == 'game') {
      await hold();
    }
    await super.save(data);
  }
}

void main() {
  late Directory directory;
  late SessionRepository repository;
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      maiaPlaySidePreferenceKey: PlayerSide.black.name,
      maiaPlayEloPreferenceKey: 1800,
      maiaTimePresetPreferenceKey: TimePreset.custom.name,
      maiaCustomMinutesPreferenceKey: 12,
      maiaCustomIncrementPreferenceKey: 4,
      'analysisElo': 1200,
      secondMaiaEnabledPreferenceKey: true,
      secondMaiaEloPreferenceKey: 2400,
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
    directory = await Directory.systemTemp.createTemp('review-handoffs-');
    repository = SessionRepository(directory);
    ActiveSessionStore.setTestRepository(repository);
  });
  tearDown(() async {
    ActiveSessionStore.setTestRepository(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
    directory.deleteSync(recursive: true);
  });

  Map<String, dynamic> envelope() => Map<String, dynamic>.from(
    jsonDecode(File('${directory.path}/active.json').readAsStringSync()) as Map,
  );

  Future<T> storage<T>(
    WidgetTester tester,
    Future<T> Function() operation,
  ) async {
    late T value;
    Object? error;
    StackTrace? stack;
    var done = false;
    unawaited(
      operation().then(
        (result) {
          value = result;
          done = true;
        },
        onError: (Object failure, StackTrace trace) {
          error = failure;
          stack = trace;
          done = true;
        },
      ),
    );
    for (var step = 0; step < 400 && !done; step++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done, isTrue, reason: 'repository operation did not complete');
    if (error != null) Error.throwWithStackTrace(error!, stack!);
    return value;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var pass = 0; pass < 3; pass++) {
      await tester.pumpAndSettle();
      await storage(tester, repository.load);
    }
    await tester.pumpAndSettle();
  }

  Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
    for (var step = 0; step < 400 && !ready(); step++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(ready(), isTrue, reason: 'handoff did not finish');
    await settle(tester);
  }

  Future<void> action(WidgetTester tester, String label) async {
    await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
    await settle(tester);
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await settle(tester);
  }

  Future<void> screen(WidgetTester tester, String mode) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pump();
    final session = AnalysisSession.fromPgn(
      mode == 'fresh-live' ? _pgn.replaceAll('1/2-1/2', '*') : _pgn,
    );
    final active = <String, Object?>{
      'type': 'game',
      'pgn': session.pgn,
      'playerIsWhite': false,
      'timePreset': TimePreset.unlimited.name,
      'maiaUseMoveHistory': true,
      'clockPaused': true,
    };
    if (mode.startsWith('fresh')) {
      await storage(tester, () => ActiveSessionStore.save(active));
    } else {
      final branch = playSan(
        playSan(playSan(dc.Chess.initial, 'e4'), 'c5'),
        'Nc3',
      );
      await storage(
        tester,
        () => ActiveSessionStore.save({
          'type': 'review',
          'session': session.toJson(),
          'treeIsAuthoritative': true,
          'variations': TreeFixture.parseTree(session.pgn)
              .map((line) => line.toJson())
              .toList(),
          'currentFen': branch.fen,
          'playerIsWhite': false,
          'flipped': false,
          'maiaElo': 1200,
          'secondMaiaElo': 2400,
          'maiaUseMoveHistory': true,
          if (mode != 'detached') 'activeGame': active,
        }),
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [maiaRouteObserver],
        home: GamePage(
          reviewEvaluator: (_) async => const StockfishReview(0, ''),
        ),
      ),
    );
    await settle(tester);
    if (mode.startsWith('fresh')) {
      if (mode == 'fresh-live') {
        await tester.tap(find.byKey(const ValueKey('game-actions-menu')));
        await settle(tester);
        await tester.tap(find.text('Analysis Board'));
      } else {
        await tester.tap(find.widgetWithText(TextButton, 'Analysis Board'));
      }
      await settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('mainline-move-0')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('mainline-move-0')));
      await settle(tester);
    }
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(
      tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).orientation,
      dc.Side.black,
    );
  }

  for (final deleteSource in [false, true]) {
    testWidgets(
      'duplicate source context survives promote/delete=$deleteSource and child/reopen',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const duplicatePgn =
            '[Result "1-0"]\n\n'
            '1. e4 {Source note [%clk 0:00:59.123]} '
            '(1. e4 {Other note [%clk 0:00:17.5]} e5 {Other reply [%clk 0:00:16.25]}) '
            'e5 {Source reply [%clk 0:00:58.456]} 1-0';
        await storage(
          tester,
          () => ActiveSessionStore.save({
            'type': 'game',
            'pgn': duplicatePgn,
            'playerIsWhite': true,
            'forcedResult': '1-0',
            'clockPaused': true,
            'timePreset': 'unlimited',
            'whiteMillis': 59123,
            'blackMillis': 58456,
            'clockHistory': [
              [60000, 60000],
              [59123, 60000],
              [59123, 58456],
            ],
          }),
        );
        Future<void> mount() async {
          await tester.pumpWidget(
            MaterialApp(
              navigatorObservers: [maiaRouteObserver],
              home: GamePage(
                reviewEvaluator: (_) async => const StockfishReview(0, ''),
              ),
            ),
          );
          await settle(tester);
        }

        void expectContext(Map data) {
          final source = NativeTree.fromJson(
            (data['activeGame'] as Map)['tree'] as Map,
          );
          final played = source.root.branchesOn(source.playedPath).toList();
          expect(played.map((node) => node.sanMove.san), ['e4', 'e5']);
          expect(played.first.comments!.single.text, 'Source note');
          expect(played.first.clock, const Duration(milliseconds: 59123));
          expect(played.last.comments!.single.text, 'Source reply');
          expect(played.last.clock, const Duration(milliseconds: 58456));
          expect(source.root.children, hasLength(2));
          final review = NativeTree.fromJson(data['tree'] as Map);
          if (deleteSource) {
            expect(data.containsKey('sourcePath'), isTrue);
            expect(data['sourcePath'], isNull);
            expect(review.export(), isNot(contains('Source note')));
          } else {
            final selected = review.root.branchAt(
              review.readPath(data['currentPath'])!,
            )!;
            expect(selected.comments!.single.text, 'Other note');
            expect(selected.clock, const Duration(milliseconds: 17500));
            final original = review.root.branchAt(
              review.readPath(data['sourcePath'])!,
            )!;
            expect(original.comments!.single.text, 'Source reply');
            expect(original.clock, const Duration(milliseconds: 58456));
          }
        }

        Finder variationStart() => find.byWidgetPredicate(
          (widget) =>
              widget.key is ValueKey<String> &&
              (widget.key! as ValueKey<String>).value.startsWith(
                'variation-',
              ) &&
              (widget.key! as ValueKey<String>).value.endsWith('-0'),
        );
        await mount();
        await tester.tap(find.widgetWithText(TextButton, 'Analysis Board'));
        await settle(tester);
        await tester.ensureVisible(variationStart().first);
        await settle(tester);
        expect(variationStart().first.hitTestable(), findsOneWidget);
        await tester.longPress(variationStart().first);
        await settle(tester);
        await tester.tap(find.text('Make main line'));
        await settle(tester);
        if (deleteSource) {
          // Read-only Game Review retains the source played path even after a
          // structural promotion; delete that exact main-pane source context.
          final sourceMove = find.byKey(const ValueKey('mainline-move-0'));
          await tester.ensureVisible(sourceMove);
          await settle(tester);
          expect(sourceMove.hitTestable(), findsOneWidget);
          await tester.longPress(sourceMove);
          await settle(tester);
          await tester.tap(find.text('Delete from here'));
          await settle(tester);
        }
        final before = envelope();
        expectContext(before['data'] as Map);
        await action(tester, 'Board Editor');
        await tester.tap(find.byKey(const ValueKey('editor-analyze')));
        await settle(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
        expect(envelope(), before);
        await tester.pumpWidget(const SizedBox.shrink());
        await settle(tester);
        await mount();
        expect(find.byType(ReviewPage), findsOneWidget);
        expectContext(envelope()['data'] as Map);
        expect(envelope()['id'], before['id']);
        expect(envelope()['gameHistory'], before['gameHistory']);
        await tester.pumpWidget(const SizedBox.shrink());
        await settle(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final mode in ['fresh', 'fresh-live', 'restored', 'detached']) {
    testWidgets('Review editor round trip preserves source ($mode)', (
      tester,
    ) async {
      await screen(tester, mode);
      final review = tester.state(find.byType(ReviewPage));
      final board = tester.widget<cg.Chessboard>(find.byType(cg.Chessboard));
      final fen = board.controller.fen;
      final source = envelope();
      await action(tester, 'Board Editor');
      // An old board gesture/promotion callback must not edit the covered source.
      board.onMove!(dc.NormalMove.fromUci('d7d6'));
      await settle(tester);
      expect(
        dc.Chess.fromSetup(
          dc.Setup.parseFen(
            tester
                .widget<BoardEditorPage>(find.byType(BoardEditorPage))
                .initialFen,
          ),
        ).fen,
        fen,
      );
      expect(
        tester
            .widget<cg.ChessboardEditor>(find.byType(cg.ChessboardEditor))
            .orientation,
        dc.Side.black,
      );
      await tester.tap(find.byKey(const ValueKey('board-editor-flip')));
      await settle(tester);
      final editor = tester.state(find.byType(BoardEditorPage));
      await tester.tap(find.byKey(const ValueKey('editor-analyze')));
      await settle(tester);
      final child = tester.widget<AnalysisBoardPage>(
        find.byType(AnalysisBoardPage),
      );
      expect(child.initialSession.positions.single, fen);
      expect(child.initialFlipped, false);
      expect(child.maiaElo, 1200);
      expect(child.secondMaiaElo, 2400);
      expect(child.useMoveHistory, isTrue);
      tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
        dc.NormalMove.fromUci('d7d6'),
      );
      await settle(tester);
      if (mode != 'detached') {
        expect(
          await storage(
            tester,
            () => repository.readPgnForExport(source['id'] as String),
          ),
          contains('Keep this note'),
        );
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(tester.state(find.byType(BoardEditorPage)), same(editor));
      expect(envelope(), source);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(tester.state(find.byType(ReviewPage)), same(review));
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).controller.fen,
        fen,
      );
      expect(envelope(), source);
      expect(
        (await storage(tester, ActiveSessionStore.load))!['session'],
        source['data']['session'],
      );
      if (mode == 'fresh-live') {
        expect(
          tester.widget<ReviewPage>(find.byType(ReviewPage)).returnToGame,
          isTrue,
        );
        await tester.tap(find.byTooltip('Back to game'));
        await settle(tester);
        expect(find.byType(ReviewPage), findsNothing);
        expect(envelope()['id'], source['id']);
        expect(envelope()['gameHistory'], source['gameHistory']);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    });
  }

  testWidgets(
    'cancel continuation from running Review leaves Recent games unchanged',
    (tester) async {
      await screen(tester, 'fresh-live');
      final source = envelope();
      final before = (await storage(
        tester,
        repository.recent,
      )).map((g) => g.id).toList();
      await action(tester, 'Continue from here');
      expect(envelope(), source);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(envelope(), source);
      expect(
        (await storage(tester, repository.recent)).map((g) => g.id).toList(),
        before,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    },
  );

  for (final stage in _StartupStage.values) {
    testWidgets(
      'Back cannot restore source during child startup (${stage.name})',
      (tester) async {
        final delayed = _HeldContinuationRepository(directory, stage);
        repository = delayed;
        ActiveSessionStore.setTestRepository(repository);
        await screen(tester, 'fresh-live');
        final source = envelope();
        await action(tester, 'Continue from here');
        delayed.armed = true;
        await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
        for (var i = 0; i < 400 && !delayed.entered.isCompleted; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(delayed.entered.isCompleted, isTrue);
        final child = tester.state(find.byType(GamePage));
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.state(find.byType(GamePage)), same(child));
        expect(
          ModalRoute.of(tester.element(find.byType(GamePage)))!.isCurrent,
          isTrue,
        );
        if (stage == _StartupStage.beforeIdentity) expect(envelope(), source);
        delayed.release.complete();
        await settle(tester);
        expect(envelope()['id'], isNot(source['id']));
        if (stage == _StartupStage.saving) {
          final childId = envelope()['id'];
          await tester.tap(find.byKey(const ValueKey('game-home-button')));
          await settle(tester);
          await tester.tap(find.text('Cancel'));
          await settle(tester);
          expect(tester.state(find.byType(GamePage)), same(child));
          expect(envelope()['id'], childId);
        }
        await tester.binding.handlePopRoute();
        await settle(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        await settle(tester);
        expect(find.byType(ReviewPage), findsOneWidget);
        expect(envelope(), source);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await settle(tester);
      },
    );
  }

  testWidgets('failed child startup allows Back and preserves the source', (
    tester,
  ) async {
    final delayed = _HeldContinuationRepository(
      directory,
      _StartupStage.saving,
      fail: true,
    );
    repository = delayed;
    ActiveSessionStore.setTestRepository(repository);
    await screen(tester, 'fresh-live');
    final source = envelope();
    await action(tester, 'Continue from here');
    delayed.armed = true;
    await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
    for (var i = 0; i < 400 && !delayed.entered.isCompleted; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(delayed.entered.isCompleted, isTrue);
    delayed.release.complete();
    await settle(tester);
    expect(
      find.text(l10n(tester.element(find.byType(GamePage))).gameStorageFailed),
      findsOneWidget,
    );
    final writesBeforePop = delayed.gameSaves;
    await tester.binding.handlePopRoute();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(envelope(), source);
    expect(delayed.gameSaves, writesBeforePop);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  });

  testWidgets('continued Chessnut game returns the live source lease on Back', (
    tester,
  ) async {
    final board = SimulatedElectronicBoard();
    final sourceLease = BoardConnectionSession.forTransport(board).lease();
    await sourceLease.connect();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [maiaRouteObserver],
        home: GamePage(
          startingFen: dc.kInitialFEN,
          startingSide: PlayerSide.white,
          startingTimePreset: TimePreset.unlimited,
          startingBoardLease: sourceLease,
          reviewEvaluator: (_) async => const StockfishReview(0, ''),
        ),
      ),
    );
    await settle(tester);
    board.position(dc.kInitialFEN);
    await settle(tester);
    expect(sourceLease.isOwner, isTrue);
    await tester.tap(find.byKey(const ValueKey('game-actions-menu')));
    await settle(tester);
    await tester.tap(find.text('Analysis Board'));
    await settle(tester);
    final source = envelope();
    await action(tester, 'Continue from here');
    await tester.ensureVisible(
      find.byKey(const ValueKey('continuation-use-board')),
    );
    await tester.tap(find.byKey(const ValueKey('continuation-use-board')));
    await settle(tester);
    expect(sourceLease.isOwner, isFalse);
    expect(board.connects, 1);
    await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await settle(tester);
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(envelope(), source);
    expect(sourceLease.isOwner, isTrue);
    expect(sourceLease.ready, isTrue);
    expect(board.disconnects, 0);
    await tester.tap(find.byTooltip('Back to game'));
    await settle(tester);
    expect(find.text('Reconnect'), findsNothing);
    final moved = playSan(dc.Chess.initial, 'e4');
    board.position(moved.fen);
    await settle(tester);
    expect(
      (await storage(tester, ActiveSessionStore.load))!['uciMoves'],
      contains('e2e4'),
    );
    expect(board.connects, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
    await board.close();
  });

  for (final exit in ['back', 'home']) {
    testWidgets('nested Review continuation preserves both games ($exit)', (
      tester,
    ) async {
      await screen(tester, 'restored');
      final source = envelope();
      final fen = tester
          .widget<cg.Chessboard>(find.byType(cg.Chessboard))
          .controller
          .fen;
      await action(tester, 'Continue from here');
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('continuation-rating')))
            .value,
        1800,
      );
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(envelope(), source);
      await action(tester, 'Continue from here');
      // The one-game override must not rewrite the saved Play rating.
      tester
          .widget<Slider>(find.byKey(const ValueKey('continuation-rating')))
          .onChanged!(1900);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
      await settle(tester);
      final game = tester.widget<GamePage>(find.byType(GamePage));
      expect(game.onHome, isNotNull);
      expect(game.startingFen, fen);
      expect(game.startingElo, 1900);
      expect(game.startingSide, PlayerSide.black);
      expect(game.startingTimePreset, TimePreset.custom);
      expect(game.startingCustomMinutes, 12);
      expect(game.startingCustomIncrement, 4);
      expect(game.startingUseMoveHistory, isTrue);
      expect(game.startingPositionHistory, hasLength(4));
      expect(game.startingPositionHistory!.last, fen);
      final child = envelope();
      expect(child['id'], isNot(source['id']));
      expect(child['gameHistory'], isNot(source['gameHistory']));
      expect(child['data']['pgn'], isNot(contains('2001.02.03')));
      expect(
        (await SharedPreferences.getInstance()).getInt(
          maiaPlayEloPreferenceKey,
        ),
        1800,
      );
      if (exit == 'back') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.byKey(const ValueKey('game-home-button')));
      }
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await settle(tester);
      if (exit == 'back') {
        expect(envelope(), source);
        expect(find.byType(ReviewPage), findsOneWidget);
      } else {
        await waitFor(
          tester,
          () =>
              find.byType(ReviewPage).evaluate().isEmpty &&
              find.text('Start game').evaluate().isNotEmpty,
        );
        expect(await storage(tester, ActiveSessionStore.load), isNull);
        expect(find.byType(ReviewPage), findsNothing);
        expect(find.text('Start game'), findsOneWidget);
      }
      final recent = (await storage(tester, repository.recent));
      expect(recent.map((game) => game.id), contains(child['id']));
      expect(
        await storage(
          tester,
          () => repository.readPgnForExport(child['id'] as String),
        ),
        child['data']['pgn'],
      );
      expect(
        await storage(
          tester,
          () => repository.readPgnForExport(source['id'] as String),
        ),
        contains('Keep this note'),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    });
  }

  testWidgets('Home from editor child leaves a tombstone and stopped source', (
    tester,
  ) async {
    await screen(tester, 'restored');
    await action(tester, 'Board Editor');
    await tester.tap(find.byKey(const ValueKey('editor-analyze')));
    await settle(tester);
    // Child analysis retains the existing Home callback for the source game.
    final child = tester.widget<AnalysisBoardPage>(
      find.byType(AnalysisBoardPage),
    );
    expect(await storage(tester, () async => await child.onHome!()), isTrue);
    Navigator.of(tester.element(find.byType(AnalysisBoardPage)))
        .popUntil((route) => route.isFirst);
    await settle(tester);
    expect(find.byType(ReviewPage), findsNothing);
    expect(find.text('Start game'), findsOneWidget);
    expect(await storage(tester, ActiveSessionStore.load), isNull);
    expect(
      (await storage(tester, repository.recent)).single.data['pgn'],
      contains('Keep this note'),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  });

  testWidgets('Home through continued-game Review stops every source game', (
    tester,
  ) async {
    await screen(tester, 'restored');
    final source = envelope();
    await action(tester, 'Continue from here');
    await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
    await settle(tester);
    final child = envelope();
    await tester.tap(find.byKey(const ValueKey('game-actions-menu')));
    await settle(tester);
    await tester.tap(find.text('Analysis Board'));
    await settle(tester);
    await action(tester, 'Board Editor');
    await tester.tap(find.byKey(const ValueKey('editor-analyze')));
    await settle(tester);
    final analysis = tester.widget<AnalysisBoardPage>(
      find.byType(AnalysisBoardPage),
    );
    expect(await storage(tester, () async => await analysis.onHome!()), isTrue);
    Navigator.of(tester.element(find.byType(AnalysisBoardPage)))
        .popUntil((route) => route.isFirst);
    await waitFor(
      tester,
      () =>
          find.byType(ReviewPage).evaluate().isEmpty &&
          find.text('Start game').evaluate().isNotEmpty,
    );
    expect(await storage(tester, ActiveSessionStore.load), isNull);
    final recent = await storage(tester, repository.recent);
    expect(
      recent.map((game) => game.id),
      containsAll([source['id'], child['id']]),
    );
    expect(recent, hasLength(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  });

  testWidgets(
    'editor return reports storage failure and can retry source restore',
    (tester) async {
      await screen(tester, 'restored');
      final source = envelope();
      await action(tester, 'Board Editor');
      await tester.tap(find.byKey(const ValueKey('editor-analyze')));
      await settle(tester);
      final child = envelope();
      final obstruction = Directory('${directory.path}/active.json.pending');
      obstruction.createSync();
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(find.byType(BoardEditorPage), findsOneWidget);
      expect(
        find.text('Could not save analysis. The game is unchanged.'),
        findsOneWidget,
      );
      expect(envelope(), child);
      expect(tester.takeException(), isNull);
      obstruction.deleteSync();
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(envelope(), source);
      expect(find.byType(ReviewPage), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(tester);
    },
  );

  test(
    'checkpoint restore rejects future formats without touching either game',
    () async {
      await repository.save({'type': 'game', 'pgn': _pgn});
      final restore = await repository.preserveCheckpoint();
      final future = jsonEncode({'version': 2, 'id': 'future', 'data': null});
      await File('${directory.path}/active.json').writeAsString(future);
      await expectLater(
        restore(),
        throwsA(isA<UnsupportedSessionFormatException>()),
      );
      expect(
        await File('${directory.path}/active.json').readAsString(),
        future,
      );
    },
  );

  test(
    'failed child archive preserves the current and original games',
    () async {
      await repository.save({'type': 'game', 'pgn': _pgn});
      final original = envelope();
      final restore = await repository.preserveCheckpoint();
      await repository.startNew(gameStartedAt: DateTime.utc(2026, 12, 2));
      await repository.save({'type': 'game', 'pgn': '1. d4 *'});
      final child = envelope();
      await Directory('${directory.path}/games/${child['id']}.json.pending')
          .create(recursive: true);
      await expectLater(restore(), throwsA(isA<FileSystemException>()));
      expect(envelope(), child);
      expect(await repository.readPgnForExport(original['id'] as String), _pgn);
    },
  );
}
