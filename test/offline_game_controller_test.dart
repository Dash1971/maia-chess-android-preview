import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';

import 'fixtures/immediate_maia_preferences.dart';

class ManualTurnWatch extends Stopwatch {
  ManualTurnWatch(this.initial) : millis = initial;
  final int initial;
  int millis;
  @override
  int get elapsedMilliseconds => millis;
  @override
  Duration get elapsed => Duration(milliseconds: millis);
  @override
  void reset() {
    millis = 0;
  }

  @override
  void start() {
    super.start();
    millis = initial;
  }
}

List<int>? pair(ClockSnapshot? value) =>
    value == null ? null : [value.whiteMillis, value.blackMillis];

GameController start({String fen = dc.kInitialFEN, int elapsed = 17}) {
  final controller = GameController(
    clockFactory: () => ManualTurnWatch(elapsed),
  );
  controller.startNewGame(
    initialPosition: dc.Chess.fromSetup(dc.Setup.parseFen(fen)),
    headers: {'Result': '*', if (fen != dc.kInitialFEN) 'FEN': fen},
    playerSide: dc.Side.white,
    whiteMillis: 60000,
    blackMillis: 60000,
    incrementMillis: 2000,
    timed: true,
  );
  return controller;
}

void main() {
  setUp(() => setImmediateMaiaPreferences({}));
  testWidgets(
    'active clock move records one native played node and paired increment',
    (tester) async {
      final controller = start();
      controller.clock.resume(controller.position.turn, activated: true);
      expect(controller.makeMove(dc.Move.parse('e2e4')!), isTrue);
      expect(
        controller.position.fen,
        'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1',
      );
      expect(controller.ply, 1);
      expect(controller.sanMoves, ['e4']);
      expect(controller.uciMoves, ['e2e4']);
      expect(pair(controller.clockAt(1)), [61983, 60000]);
      expect(controller.savedClockHistory, [
        [60000, 60000],
        [61983, 60000],
      ]);
      expect(controller.tree.root.children, hasLength(1));
      controller.dispose();
    },
  );

  testWidgets('expired clock prevents a move or an increment', (tester) async {
    late ManualTurnWatch watch;
    final controller = GameController(
      clockFactory: () => watch = ManualTurnWatch(0),
    );
    controller.startNewGame(
      initialPosition: dc.Chess.initial,
      headers: {'Result': '*'},
      playerSide: dc.Side.white,
      whiteMillis: 1000,
      blackMillis: 7000,
      incrementMillis: 2000,
      timed: true,
    );
    controller.clock.resume(controller.position.turn, activated: true);
    watch.millis = 1000;
    expect(controller.makeMove(dc.Move.parse('e2e4')!), isFalse);
    expect(controller.ply, 0);
    expect(controller.tree.root.children, isEmpty);
    expect(controller.result, '0-1');
    expect(controller.tree.headers['Termination'], 'Time forfeit');
    expect(pair(controller.clock.value), [0, 7000]);
    expect(pair(controller.clockAt(0)), [1000, 7000]);
    controller.dispose();
  });

  testWidgets('human can claim after their own 100th reversible halfmove', (
    tester,
  ) async {
    final controller = start(fen: '4k3/8/8/8/8/8/8/R3K3 w - - 99 1');
    controller.clock.resume(controller.position.turn, activated: true);
    expect(controller.makeMove(dc.Move.parse('a1a2')!), isTrue);
    expect(controller.isPlayerTurn, isFalse);
    expect(controller.drawClaimAvailable, isTrue);
    expect(await controller.claimDraw(), isTrue);
    expect(controller.result, '1/2-1/2');
    expect(controller.tree.headers['Termination'], '50-move rule');
    expect(pair(controller.clockAt(1)), [61983, 60000]);
    expect(pair(controller.clock.value), [61983, 59983]);
    controller.dispose();
  });

  testWidgets('mandatory 150th halfmove freezes the increment checkpoint', (
    tester,
  ) async {
    final controller = start(fen: '4k3/8/8/8/8/8/8/R3K3 w - - 149 1');
    controller.clock.resume(controller.position.turn, activated: true);
    expect(controller.makeMove(dc.Move.parse('a1a2')!), isTrue);
    expect(controller.result, '1/2-1/2');
    expect(controller.naturalGameOver, isTrue);
    expect(controller.forcedResult, isNull);
    expect(pair(controller.clock.value), [61983, 60000]);
    expect(controller.clock.value.activeClock, isNull);
    controller.dispose();
  });

  testWidgets('mate precedes the mandatory 150-halfmove ending', (
    tester,
  ) async {
    final controller = start(fen: '7k/8/5KQ1/8/8/8/8/8 w - - 149 1');
    controller.clock.resume(controller.position.turn, activated: true);
    expect(controller.makeMove(dc.Move.parse('g6g7')!), isTrue);
    expect(controller.position.isCheckmate, isTrue);
    expect(controller.position.halfmoves, 150);
    expect(controller.result, '1-0');
    expect(pair(controller.clock.value), [61983, 60000]);
    controller.dispose();
  });

  for (final unknown in [false, true]) {
    testWidgets(
      'imported clock and local ${unknown ? 'unknown' : 'paired'} undo reading stay distinct',
      (tester) async {
        final tree = NativeTree.fromPgn(
          '1. e4 {[%clk 0:00:09]} e5 {Keep note} *',
        );
        final controller = GameController(
          clockFactory: () => ManualTurnWatch(17),
        );
        controller.loadGame(
          tree: tree,
          clockHistory: unknown
              ? [
                  null,
                  null,
                  [61001, 61002],
                ]
              : [
                  [60000, 60000],
                  [61001, 60000],
                  [61001, 61002],
                ],
          playerSide: dc.Side.black,
          whiteMillis: 7000,
          blackMillis: 9000,
          incrementMillis: 2000,
          timed: true,
          paused: true,
          activated: true,
          savedStatus: 'gameInProgress',
        );
        controller.takeback(1);
        expect(controller.sanMoves, ['e4']);
        expect(
          controller.tree.mainline.branches.single.clock,
          const Duration(seconds: 9),
        );
        expect(pair(controller.clock.value), [7000, 9000]);
        expect(controller.clock.paused, isTrue);
        expect(pair(controller.clockAt(1)), unknown ? null : [61001, 60000]);
        expect(controller.tree.root.mainline.last.localClockCheckpoint, isNull);
        expect(controller.tree.export(), contains('Keep note'));
        expect(controller.tree.export(), contains('[%clk 0:00:09]'));
        if (unknown) expect(controller.savedClockHistory, [null, null]);
        controller.dispose();
      },
    );
  }

  for (final notes in ['mixed', 'empty', 'absent']) {
    testWidgets(
      'takeback preserves $notes native annotations through export/reopen',
      (tester) async {
        final tree = NativeTree.fromPgn('1. e4 {Played [%clk 0:00:09]} e5 *');
        final undone = tree.root.mainline.last;
        undone.nags = [1, 14, 146];
        if (notes == 'mixed') {
          undone.comments = [
            dc.PgnComment.fromPgn(
              'Keep prose [%eval 0.42,12] [%emt 0:00:03] '
              '[%cal Ge2e4] [%csl Ye4] [%foo bar] [%clk 0:00:08]',
            ),
            const dc.PgnComment(text: 'Raw [%clk broken] prose [%clk]'),
            const dc.PgnComment(clock: Duration(seconds: 7)),
          ];
          undone.startingComments = [
            dc.PgnComment.fromPgn(
              'Starting prose [%clk invalid] [%emt 0:00:02]',
            ),
          ];
        } else if (notes == 'empty') {
          undone.comments = [];
          undone.startingComments = [
            const dc.PgnComment(clock: Duration(seconds: 7)),
          ];
        }
        final controller = GameController();
        controller.loadGame(
          tree: tree,
          clockHistory: [
            [60000, 60000],
            [59000, 60000],
            [59000, 58000],
          ],
          playerSide: dc.Side.black,
          whiteMillis: 59000,
          blackMillis: 58000,
          incrementMillis: 0,
          timed: true,
          paused: true,
          activated: true,
          savedStatus: 'gameInProgress',
        );
        expect(undone.localClockCheckpoint, isNotNull);
        controller.takeback(1);
        expect(controller.sanMoves, ['e4']);
        expect(undone.localClockCheckpoint, isNull);
        expect(
          controller.tree.root.mainline.first.clock,
          const Duration(seconds: 9),
        );
        if (notes == 'mixed') {
          expect(
            undone.startingComments!.single.makeComment(),
            dc.PgnComment.fromPgn('Starting prose [%emt 0:00:02]')
                .makeComment(),
          );
        }
        controller.clock.resume(controller.position.turn, activated: true);
        expect(controller.makeMove(dc.Move.parse('c7c5')!), isTrue);
        expect(controller.sanMoves, ['e4', 'c5']);
        final reopened = NativeTree.fromJson(controller.tree.toJson());
        final reopenedUndone = reopened.root.mainline.first.children
            .singleWhere((branch) => branch.sanMove.san == 'e5');
        for (final branch in [undone, reopenedUndone]) {
          expect(branch.nags, [1, 14, 146]);
          expect(branch.clock, isNull);
          if (notes == 'mixed') {
            expect(branch.comments!.map((c) => c.makeComment()), [
              dc.PgnComment.fromPgn(
                'Keep prose [%eval 0.42,12] [%emt 0:00:03] '
                '[%cal Ge2e4] [%csl Ye4] [%foo bar]',
              ).makeComment(),
              dc.PgnComment.fromPgn('Raw prose [%clk]').makeComment(),
            ]);
            expect(
              branch.startingComments!.single.makeComment(),
              dc.PgnComment.fromPgn('Starting prose [%emt 0:00:02]')
                  .makeComment(),
            );
          } else {
            expect(branch.comments, isNull);
            expect(branch.startingComments, isNull);
          }
        }
        if (notes == 'mixed') {
          expect(controller.exportPgn(), contains('Keep prose'));
          expect(controller.exportPgn(), isNot(contains('[%clk broken]')));
        }
        controller.dispose();
      },
    );
  }

  testWidgets('free first move preserves the Black-to-move root checkpoint', (
    tester,
  ) async {
    const fen = '4k3/8/8/8/8/8/p7/4K3 b - - 0 1';
    final controller = GameController(clockFactory: () => ManualTurnWatch(17));
    controller.loadGame(
      tree: NativeTree.fromPgn(AnalysisSession.fromFen(fen).pgn),
      clockHistory: [
        [30000, 60000],
      ],
      playerSide: dc.Side.black,
      whiteMillis: 30000,
      blackMillis: 60000,
      incrementMillis: 2000,
      timed: true,
      paused: true,
      activated: false,
      savedStatus: 'gameInProgress',
    );
    controller.resume();
    await tester.pump(const Duration(seconds: 10));
    expect(pair(controller.clock.value), [30000, 60000]);
    expect(pair(controller.clockAt(0)), [30000, 60000]);
    expect(controller.makeMove(dc.Move.parse('a2a1q')!), isTrue);
    expect(pair(controller.clockAt(1)), [30000, 60000]);
    expect(pair(controller.clockAt(0)), [30000, 60000]);
    expect(controller.uciMoves, ['a2a1q']);
    controller.dispose();
  });
  testWidgets(
    'Review annotations retain source headers and local clock pairs',
    (tester) async {
      final source = NativeTree.fromPgn(
        '[White "Original Player"]\n[Date "2026.12.01"]\n\n1. e4 {[%clk 0:00:09]} e5 *',
      );
      final controller = GameController(
        clockFactory: () => ManualTurnWatch(17),
      );
      controller.timePreset = TimePreset.custom;
      controller.customMinutes = 1;
      controller.loadGame(
        tree: source,
        clockHistory: [
          [60000, 60000],
          null,
          [61001, 61002],
        ],
        playerSide: dc.Side.white,
        whiteMillis: 61001,
        blackMillis: 61002,
        incrementMillis: 0,
        timed: true,
        paused: true,
        activated: true,
        savedStatus: 'gameInProgress',
      );
      final edited = source.copy();
      edited.headers['White'] = 'Annotation import';
      edited.headers['Date'] = '2026.12.03';
      controller.acceptAnnotations(edited, source.playedPath);
      final saved = controller.snapshot();
      expect(controller.tree.headers['White'], 'Original Player');
      expect(controller.tree.headers['Date'], '2026.12.01');
      expect(saved['clockHistory'], [
        [60000, 60000],
        null,
        [61001, 61002],
      ]);
      expect(
        controller.tree.mainline.branches.first.clock,
        const Duration(seconds: 9),
      );
      expect(controller.clockAt(1), isNull);
      expect(controller.tree.export(), contains('[%clk 0:00:09]'));
      controller.dispose();
    },
  );
  testWidgets(
    'live takeback keeps charged time and historical metadata distinct',
    (tester) async {
      final watch = ManualTurnWatch(0);
      final controller = GameController(clockFactory: () => watch);
      controller.loadGame(
        tree: NativeTree.fromPgn('1. e4 e5 *'),
        clockHistory: [
          [60000, 60000],
          [60000, 60000],
          [60000, 62000],
        ],
        playerSide: dc.Side.white,
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 2000,
        timed: true,
        paused: false,
        activated: true,
        savedStatus: 'gameInProgress',
      );
      watch.millis = 500;
      controller.takeback(2);
      expect(controller.ply, 0);
      expect(pair(controller.clock.value), [4500, 7000]);
      expect(controller.clock.value.activeClock, dc.Side.white);
      expect(pair(controller.clockAt(0)), [60000, 60000]);
      expect(controller.savedClockHistory, [
        [60000, 60000],
      ]);
      watch.millis = 100;
      controller.pause();
      controller.resume();
      expect(pair(controller.clock.value), [4400, 7000]);
      expect(controller.clock.value.activeClock, isNull);
      expect(controller.makeMove(dc.Move.parse('e2e4')!), isTrue);
      expect(pair(controller.clockAt(1)), [4400, 7000]);
      controller.dispose();
    },
  );

  testWidgets(
    'paused drill takeback preserves its pair and activation without starting a watch',
    (tester) async {
      final watch = ManualTurnWatch(0);
      final drill = EndgameDrillController()
        ..config = const DrillConfig(kind: EndgameKind.queen, seconds: 30);
      final controller = GameController(
        clockFactory: () => watch,
        drill: drill,
      );
      controller.loadGame(
        tree: NativeTree.fromPgn('1. e4 e5 *'),
        clockHistory: [
          [60000, 60000],
        ],
        playerSide: dc.Side.white,
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 2000,
        timed: true,
        paused: false,
        activated: true,
        savedStatus: 'gameInProgress',
      );
      watch.millis = 500;
      controller.pause();
      await controller.takeBack();
      expect(controller.ply, 0);
      expect(pair(controller.clock.value), [4500, 7000]);
      expect(controller.clock.paused, true);
      expect(controller.clock.activated, true);
      expect(watch.isRunning, false);
      controller.resume();
      expect(controller.clock.value.activeClock, dc.Side.white);
      expect(controller.clock.activated, true);
      expect(pair(controller.clock.value), [4500, 7000]);
      controller.dispose();
      drill.dispose();
    },
  );

  testWidgets(
    'zero-move restore keeps saved pairs and uses free-first policy',
    (tester) async {
      final watch = ManualTurnWatch(0);
      final controller = GameController(clockFactory: () => watch);
      await controller.restoreGameRecord({
        'type': 'game',
        'pgn': NativeTree.fromPgn('*').export(),
        'timePreset': 'custom',
        'customMinutes': 1,
        'customIncrement': 2,
        'playerIsWhite': true,
        'whiteMillis': 12345,
        'blackMillis': 23456,
        'clockPaused': false,
        'savedAt': '2001-01-01T00:00:00Z',
        'clockHistory': [
          [60000, 60000],
        ],
      });
      expect(pair(controller.clock.value), [12345, 23456]);
      expect(pair(controller.clockAt(0)), [60000, 60000]);
      expect(controller.clock.value.activeClock, isNull);
      watch.millis = 900000;
      await tester.pump(const Duration(minutes: 1));
      expect(pair(controller.clock.value), [12345, 23456]);
      expect(controller.makeMove(dc.Move.parse('e2e4')!), isTrue);
      expect(pair(controller.clockAt(1)), [12345, 23456]);
      expect(controller.clock.value.activeClock, dc.Side.black);
      controller.dispose();
    },
  );

  for (final pgn in ['1. e4 *', '1. e4 e5 *']) {
    testWidgets('process-dead time preserves both saved pairs at $pgn', (
      tester,
    ) async {
      final watch = ManualTurnWatch(0);
      final controller = GameController(clockFactory: () => watch);
      final tree = NativeTree.fromPgn('[Date "2000.01.02"]\n\n$pgn');
      final history = List.generate(
        tree.playedPath.size + 1,
        (_) => [60000, 60000],
      );
      await controller.restoreGameRecord({
        'type': 'game',
        'pgn': tree.exportPlayed(),
        'tree': tree.toJson(),
        'timePreset': 'blitz',
        'playerIsWhite':
            tree.root.nodeAt(tree.playedPath).position.turn == dc.Side.white,
        'whiteMillis': 12345,
        'blackMillis': 23456,
        'clockHistory': history,
        'clockPaused': false,
        'savedAt': '2000-01-02T00:00:00Z',
      });
      expect(pair(controller.clock.value), [12345, 23456]);
      expect(controller.savedClockHistory, history);
      expect(controller.tree.headers['Date'], '2000.01.02');
      expect(controller.finished, false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(pair(controller.clock.value), [12345, 23456]);
      expect(controller.finished, false);
      controller.dispose();
    });
  }

  testWidgets(
    'old completed timeout preserves its result and exact saved history',
    (tester) async {
      final controller = GameController(clockFactory: () => ManualTurnWatch(0));
      final tree = NativeTree.fromPgn(
        '[Date "2000.01.02"]\n[Termination "Time forfeit"]\n\n1. e4 e5 0-1',
      );
      final history = [
        [60000, 60000],
        [58000, 60000],
        [0, 23456],
      ];
      await controller.restoreGameRecord({
        'type': 'game',
        'pgn': tree.exportPlayed(),
        'tree': tree.toJson(),
        'timePreset': 'blitz',
        'playerIsWhite': true,
        'whiteMillis': 0,
        'blackMillis': 23456,
        'clockHistory': history,
        'clockPaused': false,
        'savedAt': '2000-01-02T00:00:00Z',
        'forcedResult': '0-1',
        'statusCode': 'whiteOutOfTime',
      });
      expect(controller.result, '0-1');
      expect(controller.statusCode, 'whiteOutOfTime');
      expect(controller.tree.headers['Termination'], 'Time forfeit');
      expect(controller.tree.headers['Date'], '2000.01.02');
      expect(pair(controller.clock.value), [0, 23456]);
      expect(controller.savedClockHistory, history);
      expect(controller.clock.value.activeClock, isNull);
      controller.dispose();
    },
  );

  for (final publicCommand in [false, true]) {
    testWidgets(
      'takeback public=$publicCommand cannot replace an expired position or its timeout material',
      (tester) async {
        final watch = ManualTurnWatch(0);
        final controller = GameController(clockFactory: () => watch);
        controller.loadGame(
          tree: NativeTree.fromPgn(
            '[SetUp "1"]\n[FEN "4k3/8/8/8/8/8/8/R3K3 w - - 0 1"]\n\n1. Ra2 Kd7 *',
          ),
          clockHistory: null,
          playerSide: dc.Side.white,
          whiteMillis: 1000,
          blackMillis: 7000,
          incrementMillis: 2000,
          timed: true,
          paused: false,
          activated: true,
          savedStatus: 'gameInProgress',
        );
        watch.millis = 1000;
        if (publicCommand) {
          await controller.takeBack();
        } else {
          controller.takeback(1);
        }
        expect(controller.ply, 2);
        expect(controller.result, '1/2-1/2');
        expect(controller.statusCode, 'timeoutInsufficientMaterial');
        expect(controller.tree.headers['Termination'], 'Time forfeit');
        expect(pair(controller.clock.value), [0, 7000]);
        controller.dispose();
      },
    );
  }
  testWidgets('claim command checks deadline before presentation tick', (
    tester,
  ) async {
    late ManualTurnWatch watch;
    final controller = GameController(
      clockFactory: () => watch = ManualTurnWatch(0),
    );
    controller.startNewGame(
      initialPosition: dc.Chess.fromSetup(
        dc.Setup.parseFen('4k2r/8/8/8/8/8/8/R3K3 w - - 100 1'),
      ),
      headers: {'Result': '*'},
      playerSide: dc.Side.white,
      whiteMillis: 1000,
      blackMillis: 7000,
      incrementMillis: 2000,
      timed: true,
    );
    controller.clock.resume(controller.position.turn, activated: true);
    expect(controller.drawClaimAvailable, isTrue);
    watch.millis = 1000;
    expect(await controller.claimDraw(), isFalse);
    expect(controller.result, '0-1');
    expect(controller.tree.headers['Termination'], 'Time forfeit');
    expect(controller.ply, 0);
    expect(pair(controller.clock.value), [0, 7000]);
    controller.dispose();
  });
}
