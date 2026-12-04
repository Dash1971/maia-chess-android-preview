import 'fixtures/review_contract.dart';
import 'fixtures/view.dart';
import 'fixtures/pump_io.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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
  Future<void> save(
    Map<String, dynamic> data, {
    bool newAnalysisVisit = false,
  }) async {
    if (data['type'] == 'game') gameSaves++;
    if (armed && stage == _StartupStage.saving && data['type'] == 'game') {
      await hold();
    }
    await super.save(data, newAnalysisVisit: newAnalysisVisit);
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

  Future<void> settle(WidgetTester tester) async {
    for (var pass = 0; pass < 3; pass++) {
      await tester.pumpAndSettle();
      await pumpIo(tester, repository.load);
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await settle(tester);
  }

  Future<void> mount(WidgetTester tester, {GamePage? page}) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [maiaRouteObserver],
        home:
            page ??
            GamePage(
              maiaEvaluator: (_, _) async => Float32List(4352),
              reviewEvaluator: (_) async => const StockfishReview(0, ''),
            ),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await settle(tester);
  }

  Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
    await pumpUntil(
      tester,
      ready,
      maxSteps: 400,
      reason: 'handoff did not finish',
    );
    await settle(tester);
  }

  Future<void> analyzeEditor(WidgetTester tester) async {
    await tap(tester, find.byKey(const ValueKey('editor-analyze')));
    await waitFor(
      tester,
      () => find.byType(AnalysisBoardPage).evaluate().isNotEmpty,
    );
  }

  Future<void> action(WidgetTester tester, String label) async {
    await tap(tester, find.byKey(const ValueKey('analysis-actions-menu')));
    await tester.ensureVisible(find.text(label));
    await tap(tester, find.text(label));
  }

  Future<void> screen(WidgetTester tester, String mode) async {
    setTestView(tester, const Size(800, 1000));
    await tester.pump();
    final session = AnalysisSession.fromPgn(
      mode == 'fresh-live' ? _pgn.replaceAll('1/2-1/2', '*') : _pgn,
    );
    final active = <String, Object?>{
      'schema': 2,
      'type': 'game',
      'tree': NativeTree.fromPgn(session.pgn).toJson(),
      'pgn': session.pgn,
      'playerIsWhite': false,
      'timePreset': TimePreset.unlimited.name,
      'maiaUseMoveHistory': true,
      'clockPaused': true,
    };
    if (mode.startsWith('fresh')) {
      await pumpIo(tester, () => ActiveSessionStore.save(active));
    } else {
      final branch = playSan(
        playSan(playSan(dc.Chess.initial, 'e4'), 'c5'),
        'Nc3',
      );
      await pumpIo(
        tester,
        () => ActiveSessionStore.save({
          'schema': 2,
          'type': 'review',
          'session': session.toJson(),
          'tree': NativeTree.fromPgn(session.pgn).toJson(),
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
    await mount(tester);
    if (mode.startsWith('fresh')) {
      if (mode == 'fresh-live') {
        await tap(tester, find.byKey(const ValueKey('game-actions-menu')));
        await tester.tap(find.text('Analysis Board'));
      } else {
        await tester.tap(find.widgetWithText(TextButton, 'Analysis Board'));
      }
      await settle(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('mainline-move-0')));
      await settle(tester);
      await tap(tester, find.byKey(const ValueKey('mainline-move-0')));
    }
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(reviewBoard(tester).orientation, dc.Side.black);
  }

  testWidgets(
    'game Review protects played moves through promotion and child/reopen',
    (tester) async {
      setTestView(tester, const Size(800, 1000));
      const duplicatePgn =
          '[Result "1-0"]\n\n'
          '1. e4 \$14 {Source note [%clk 0:00:59.123]} '
          '(1. e4 \$15 {Other note [%clk 0:00:17.5]} e5 {Other reply [%clk 0:00:16.25]}) '
          'e5 {Source reply [%clk 0:00:58.456]} 1-0';
      await pumpIo(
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
      void expectContext(Map data) {
        expect(data.containsKey('session'), isFalse);
        final game = data['activeGame'] as Map;
        expect(game.containsKey('positions'), isFalse);
        expect(game.containsKey('uciMoves'), isFalse);
        final source = NativeTree.fromJson(
          (data['activeGame'] as Map)['tree'] as Map,
        );
        final played = source.root.branchesOn(source.playedPath).toList();
        expect(played.map((node) => node.sanMove.san), ['e4', 'e5']);
        expect(played.first.comments!.single.text, 'Source note');
        expect(played.first.nags, [14]);
        expect(played.first.clock, const Duration(milliseconds: 59123));
        expect(played.last.comments!.single.text, 'Source reply');
        expect(played.last.clock, const Duration(milliseconds: 58456));
        expect(source.root.children, hasLength(2));
        final review = NativeTree.fromJson(data['tree'] as Map);
        expect(data.containsKey('sourcePath'), isFalse);
        final selected = review.root.branchAt(
          review.readPath(data['currentPath'])!,
        )!;
        expect(selected.comments!.single.text, 'Other note');
        expect(selected.nags, [15]);
        expect(selected.clock, const Duration(milliseconds: 17500));
        final original = review.root.branchAt(review.playedPath)!;
        expect(original.comments!.single.text, 'Source reply');
        expect(original.clock, const Duration(milliseconds: 58456));
      }

      Finder variationStart() => find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('variation-') &&
            (widget.key! as ValueKey<String>).value.endsWith('-0'),
      );
      await mount(tester);
      await tap(tester, find.widgetWithText(TextButton, 'Analysis Board'));
      await tester.ensureVisible(variationStart().first);
      await settle(tester);
      expect(variationStart().first.hitTestable(), findsOneWidget);
      await tester.longPress(variationStart().first);
      await settle(tester);
      await tap(tester, find.text('Make main line'));
      // A promoted alternative does not make recorded source moves editable.
      final sourceMove = find.byKey(const ValueKey('mainline-move-0'));
      await tester.ensureVisible(sourceMove);
      await settle(tester);
      await tester.longPress(sourceMove);
      await settle(tester);
      expect(find.text('Delete from here'), findsNothing);
      await tester.ensureVisible(variationStart().first);
      await tap(tester, variationStart().first);
      final before = envelope();
      expectContext(before['data'] as Map);
      await action(tester, 'Board Editor');
      await analyzeEditor(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(envelope(), before);
      await close(tester);
      await mount(tester);
      expect(find.byType(ReviewPage), findsOneWidget);
      expectContext(envelope()['data'] as Map);
      expect(envelope()['id'], before['id']);
      expect(envelope()['gameHistory'], before['gameHistory']);
      await close(tester);
      expect(tester.takeException(), isNull);
    },
  );

  for (final mode in ['fresh', 'fresh-live', 'restored', 'detached']) {
    testWidgets('Review editor round trip preserves source ($mode)', (
      tester,
    ) async {
      await screen(tester, mode);
      final review = tester.state(find.byType(ReviewPage));
      final board = reviewBoard(tester);
      final fen = board.controller.fen;
      var source = envelope();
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
      await tap(tester, find.byKey(const ValueKey('board-editor-flip')));
      final editor = tester.state(find.byType(BoardEditorPage));
      await analyzeEditor(tester);
      final child = tester.widget<AnalysisBoardPage>(
        find.byType(AnalysisBoardPage),
      );
      expect(child.initialSession.positions.single, fen);
      expect(child.initialFlipped, false);
      expect(child.maiaElo, 1200);
      expect(child.secondMaiaElo, 2400);
      expect(child.useMoveHistory, isTrue);
      reviewBoard(tester).onMove!(dc.NormalMove.fromUci('d7d6'));
      await settle(tester);
      if (mode != 'detached') {
        expect(
          await pumpIo(
            tester,
            () => repository.readPgnForExport(source['id'] as String),
          ),
          contains('Keep this note'),
        );
      }
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      if (mode == 'restored') {
        final childFen = reviewBoard(tester).controller.fen;
        await close(tester);
        await mount(tester);
        await waitFor(
          tester,
          () => find.byType(AnalysisBoardPage).evaluate().isNotEmpty,
        );
        expect(reviewBoard(tester).controller.fen, childFen);
        expect(reviewBoard(tester).orientation, dc.Side.white);
        final restored = envelope();
        expect(restored['id'], source['id']);
        expect(restored['gameHistory'], source['gameHistory']);
        expect(restored['data']['tree'], source['data']['tree']);
        expect(
          restored['data']['activeGame']['tree'],
          source['data']['activeGame']['tree'],
        );
        // Restoring the normal game refreshes its status/save timestamp.
        source = restored;
      }
      await tap(tester, find.byTooltip('Back'));
      expect(
        tester.state(find.byType(BoardEditorPage)),
        mode == 'restored' ? isNot(same(editor)) : same(editor),
      );
      expect(envelope(), source);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(
        tester.state(find.byType(ReviewPage)),
        mode == 'restored' ? isNot(same(review)) : same(review),
      );
      expect(reviewBoard(tester).controller.fen, fen);
      expect(envelope(), source);
      expect(
        (await pumpIo(tester, ActiveSessionStore.load))!['tree'],
        source['data']['tree'],
      );
      if (mode == 'fresh-live') {
        expect(
          tester.widget<ReviewPage>(find.byType(ReviewPage)).returnToGame,
          isTrue,
        );
        await tap(tester, find.byTooltip('Back to game'));
        expect(find.byType(ReviewPage), findsNothing);
        expect(envelope()['id'], source['id']);
        expect(envelope()['gameHistory'], source['gameHistory']);
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets(
    'cancel continuation from running Review leaves Recent games unchanged',
    (tester) async {
      await screen(tester, 'fresh-live');
      final source = envelope();
      final before = (await pumpIo(
        tester,
        repository.recent,
      )).map((g) => g.id).toList();
      await action(tester, 'Continue from here');
      expect(envelope(), source);
      await tap(tester, find.text('Cancel'));
      expect(envelope(), source);
      expect(
        (await pumpIo(tester, repository.recent)).map((g) => g.id).toList(),
        before,
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  for (final (stage, fail) in [
    for (final stage in _StartupStage.values) (stage, false),
    (_StartupStage.saving, true),
  ]) {
    testWidgets(
      'child startup protects source (${stage.name}, failure=$fail)',
      (tester) async {
        final delayed = _HeldContinuationRepository(
          directory,
          stage,
          fail: fail,
        );
        repository = delayed;
        ActiveSessionStore.setTestRepository(repository);
        await screen(tester, 'fresh-live');
        final source = envelope();
        await action(tester, 'Continue from here');
        delayed.armed = true;
        await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
        await pumpUntil(
          tester,
          () => delayed.entered.isCompleted,
          maxSteps: 400,
        );
        final child = tester.state(find.byType(GamePage));
        if (!fail) {
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.state(find.byType(GamePage)), same(child));
          expect(
            ModalRoute.of(tester.element(find.byType(GamePage)))!.isCurrent,
            isTrue,
          );
          if (stage == _StartupStage.beforeIdentity) expect(envelope(), source);
        }
        delayed.release.complete();
        await settle(tester);
        if (fail) {
          expect(
            find.text(
              l10n(tester.element(find.byType(GamePage))).gameStorageFailed,
            ),
            findsOneWidget,
          );
        } else {
          expect(envelope()['id'], isNot(source['id']));
          if (stage == _StartupStage.saving) {
            final childId = envelope()['id'];
            await tap(tester, find.byKey(const ValueKey('game-home-button')));
            await tap(tester, find.text('Cancel'));
            expect(tester.state(find.byType(GamePage)), same(child));
            expect(envelope()['id'], childId);
          }
        }
        final writesBeforePop = delayed.gameSaves;
        await tester.binding.handlePopRoute();
        if (fail) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        }
        await settle(tester);
        if (!fail) {
          await tap(tester, find.widgetWithText(FilledButton, 'Continue'));
        }
        expect(find.byType(ReviewPage), findsOneWidget);
        expect(envelope(), source);
        if (fail) expect(delayed.gameSaves, writesBeforePop);
        expect(tester.takeException(), isNull);
        await close(tester);
      },
    );
  }

  testWidgets('continued Chessnut game returns the live source lease on Back', (
    tester,
  ) async {
    final board = SimulatedElectronicBoard();
    final sourceLease = BoardConnectionSession.forTransport(board).lease();
    await sourceLease.connect();
    await mount(
      tester,
      page: GamePage(
        startingFen: dc.kInitialFEN,
        startingSide: PlayerSide.white,
        startingTimePreset: TimePreset.unlimited,
        startingBoardLease: sourceLease,
        reviewEvaluator: (_) async => const StockfishReview(0, ''),
      ),
    );
    board.position(dc.kInitialFEN);
    await settle(tester);
    expect(sourceLease.isOwner, isTrue);
    await tap(tester, find.byKey(const ValueKey('game-actions-menu')));
    await tap(tester, find.text('Analysis Board'));
    final source = envelope();
    await action(tester, 'Continue from here');
    await tester.ensureVisible(
      find.byKey(const ValueKey('continuation-use-board')),
    );
    await tap(tester, find.byKey(const ValueKey('continuation-use-board')));
    expect(sourceLease.isOwner, isFalse);
    expect(board.connects, 1);
    await tap(tester, find.byKey(const ValueKey('continuation-start-game')));
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, find.widgetWithText(FilledButton, 'Continue'));
    expect(find.byType(ReviewPage), findsOneWidget);
    expect(envelope(), source);
    expect(sourceLease.isOwner, isTrue);
    expect(sourceLease.ready, isTrue);
    expect(board.disconnects, 0);
    await tap(tester, find.byTooltip('Back to game'));
    expect(find.text('Reconnect'), findsNothing);
    final moved = playSan(dc.Chess.initial, 'e4');
    board.position(moved.fen);
    await settle(tester);
    expect(
      NativeTree.fromJson(
        (await pumpIo(tester, ActiveSessionStore.load))!['tree'] as Map,
      ).uciMoves,
      contains('e2e4'),
    );
    expect(board.connects, 1);
    expect(tester.takeException(), isNull);
    await close(tester);
    await board.close();
  });

  for (final exit in ['back', 'home']) {
    testWidgets('nested Review continuation preserves both games ($exit)', (
      tester,
    ) async {
      await screen(tester, 'restored');
      final source = envelope();
      final fen = reviewBoard(tester).controller.fen;
      await action(tester, 'Continue from here');
      expect(
        tester
            .widget<Slider>(find.byKey(const ValueKey('continuation-rating')))
            .value,
        1800,
      );
      await tap(tester, find.text('Cancel'));
      expect(envelope(), source);
      await action(tester, 'Continue from here');
      // The one-game override must not rewrite the saved Play rating.
      tester
          .widget<Slider>(find.byKey(const ValueKey('continuation-rating')))
          .onChanged!(1900);
      await settle(tester);
      await tap(tester, find.byKey(const ValueKey('continuation-start-game')));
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
      await tap(tester, find.widgetWithText(FilledButton, 'Continue'));
      if (exit == 'back') {
        expect(envelope(), source);
        expect(find.byType(ReviewPage), findsOneWidget);
      } else {
        await waitFor(
          tester,
          () =>
              find.byType(ReviewPage).evaluate().isEmpty &&
              find.text('Play').evaluate().isNotEmpty,
        );
        expect(await pumpIo(tester, ActiveSessionStore.load), isNull);
        expect(find.byType(ReviewPage), findsNothing);
        expect(find.text('Play'), findsOneWidget);
      }
      final recent = (await pumpIo(tester, repository.recent));
      expect(recent.map((game) => game.id), contains(child['id']));
      expect(
        await pumpIo(
          tester,
          () => repository.readPgnForExport(child['id'] as String),
        ),
        child['data']['pgn'],
      );
      expect(
        await pumpIo(
          tester,
          () => repository.readPgnForExport(source['id'] as String),
        ),
        contains('Keep this note'),
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  for (final continued in [false, true]) {
    testWidgets(
      'Home from editor analysis stops ${continued ? 'both nested games' : 'the source'}',
      (tester) async {
        await screen(tester, 'restored');
        final source = envelope();
        Map<String, dynamic>? child;
        if (continued) {
          await action(tester, 'Continue from here');
          await tap(
            tester,
            find.byKey(const ValueKey('continuation-start-game')),
          );
          child = envelope();
          await tap(tester, find.byKey(const ValueKey('game-actions-menu')));
          await tap(tester, find.text('Analysis Board'));
        }
        await action(tester, 'Board Editor');
        await analyzeEditor(tester);
        final analysis = tester.widget<AnalysisBoardPage>(
          find.byType(AnalysisBoardPage),
        );
        expect(
          await pumpIo(tester, () async => await analysis.onHome!()),
          isTrue,
        );
        Navigator.of(tester.element(find.byType(AnalysisBoardPage)))
            .popUntil((route) => route.isFirst);
        await waitFor(
          tester,
          () =>
              find.byType(ReviewPage).evaluate().isEmpty &&
              find.text('Play').evaluate().isNotEmpty,
        );
        expect(await pumpIo(tester, ActiveSessionStore.load), isNull);
        expect(find.byType(ReviewPage), findsNothing);
        expect(find.text('Play'), findsOneWidget);
        final recent = await pumpIo(tester, repository.recent);
        if (continued) {
          expect(
            recent.map((game) => game.id),
            containsAll([source['id'], child!['id']]),
          );
          expect(recent, hasLength(2));
        } else {
          expect(recent.single.data['pgn'], contains('Keep this note'));
        }
        expect(tester.takeException(), isNull);
        await close(tester);
      },
    );
  }

  testWidgets(
    'editor return reports storage failure and can retry source restore',
    (tester) async {
      await screen(tester, 'restored');
      final source = envelope();
      await action(tester, 'Board Editor');
      await analyzeEditor(tester);
      final child = envelope();
      final obstruction = Directory('${directory.path}/active.json.pending');
      obstruction.createSync();
      await tap(tester, find.byTooltip('Back'));
      expect(find.byType(BoardEditorPage), findsOneWidget);
      expect(
        find.text('Could not save analysis. The game is unchanged.'),
        findsOneWidget,
      );
      expect(envelope(), child);
      expect(tester.takeException(), isNull);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(envelope(), source);
      expect(find.byType(ReviewPage), findsOneWidget);
      reviewBoard(tester).onMove!(dc.NormalMove.fromUci('d7d6'));
      await settle(tester);
      final editedFen = reviewBoard(tester).controller.fen;
      expect(editedFen, isNot(source['data']['currentFen']));
      expect(
        envelope(),
        source,
      ); // E1 is pending while the E0 return still fails.
      obstruction.deleteSync();
      if (find.byType(SnackBar).hitTestable().evaluate().isNotEmpty) {
        await tester.drag(
          find.byType(SnackBar).hitTestable().last,
          const Offset(0, 120),
        );
        await settle(tester);
      }
      await action(tester, 'Board Editor');
      await analyzeEditor(tester);
      final saved = await pumpIo(tester, ActiveSessionStore.load);
      expect(saved!['currentFen'], editedFen);
      final savedTree = NativeTree.fromJson(saved['tree'] as Map);
      expect(
        savedTree.root
            .nodeAt(savedTree.readPath(saved['currentPath'])!)
            .position
            .fen,
        editedFen,
      );
      await close(tester);
      await mount(tester);
      await waitFor(
        tester,
        () => find.byType(AnalysisBoardPage).evaluate().isNotEmpty,
      );
      final restoredSource = tester
          .widgetList<ReviewPage>(find.byType(ReviewPage, skipOffstage: false))
          .first;
      expect(restoredSource.initialCurrentFen, editedFen);
      expect(
        (await pumpIo(tester, ActiveSessionStore.load))!['tree'],
        saved['tree'],
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    },
  );

  for (final home in [false, true]) {
    testWidgets(
      'late Review notification cannot overwrite ${home ? 'Home' : 'returned game'}',
      (tester) async {
        await screen(tester, 'fresh');
        final review = tester.widget<ReviewPage>(find.byType(ReviewPage));
        final lateTree = NativeTree.fromPgn(
          _pgn.replaceFirst('1. e4', '{[%eval 1.23]} 1. e4'),
        );
        final release = Completer<void>();
        final callback = release.future.then(
          (_) => review.onSessionChanged(lateTree, lateTree.playedPath, true),
        );
        if (home) {
          await tap(tester, find.byTooltip('Home'));
        } else {
          await tester.binding.handlePopRoute();
          await settle(tester);
        }
        expect(find.byType(ReviewPage), findsNothing);
        final before = envelope();
        release.complete();
        await pumpIo(tester, () => callback);
        await settle(tester);
        expect(envelope(), before);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await settle(tester);
      },
    );
  }

  test(
    'checkpoint restore preserves an unreadable child and restores its source',
    () async {
      await repository.save({'type': 'game', 'pgn': _pgn});
      final restore = await repository.preserveCheckpoint();
      final future = jsonEncode({'version': 2, 'id': 'future', 'data': null});
      await File('${directory.path}/active.json').writeAsString(future);
      await restore();
      expect((await repository.load())!['pgn'], _pgn);
      final preserved = directory.listSync().whereType<File>().singleWhere(
        (file) => file.path.contains('.unreadable-'),
      );
      expect(await preserved.readAsString(), future);
      expect(repository.takeUnreadableNotice(), true);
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
