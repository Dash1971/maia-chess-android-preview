import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';

class ManualTurnWatch extends Stopwatch {
  ManualTurnWatch(this.millis);
  int millis;
  @override
  int get elapsedMilliseconds => millis;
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
  testWidgets(
    'legal move records one native played node and paired increment',
    (tester) async {
      final controller = start();
      controller.resume(activated: true);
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
    controller.resume(activated: true);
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
    controller.resume(activated: true);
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
    controller.resume(activated: true);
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
    controller.resume(activated: true);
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
        expect(
          pair(controller.clock.value),
          unknown ? [7000, 8983] : [61001, 59983],
        );
        expect(pair(controller.clockAt(1)), unknown ? null : [61001, 60000]);
        expect(controller.tree.root.mainline.last.localClockCheckpoint, isNull);
        expect(controller.tree.export(), contains('Keep note'));
        expect(controller.tree.export(), contains('[%clk 0:00:09]'));
        if (unknown) expect(controller.savedClockHistory, [null, null]);
        controller.dispose();
      },
    );
  }

  testWidgets(
    'Black-to-move arbitrary root keeps its paired drill checkpoint',
    (tester) async {
      const fen = '4k3/8/8/8/8/8/p7/4K3 b - - 0 1';
      final controller = GameController(
        clockFactory: () => ManualTurnWatch(17),
      );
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
      controller.resume(activated: false);
      await tester.pump(const Duration(seconds: 10));
      expect(pair(controller.clock.value), [30000, 60000]);
      expect(pair(controller.clockAt(0)), [30000, 60000]);
      expect(controller.makeMove(dc.Move.parse('a2a1q')!), isTrue);
      expect(pair(controller.clockAt(1)), [30000, 62000]);
      expect(pair(controller.clockAt(0)), [30000, 60000]);
      expect(controller.uciMoves, ['a2a1q']);
      controller.dispose();
    },
  );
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
  testWidgets('claim command checks deadline before presentation tick', (
    tester,
  ) async {
    late ManualTurnWatch watch;
    final controller = GameController(
      clockFactory: () => watch = ManualTurnWatch(0),
    );
    addTearDown(controller.dispose);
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
    controller.resume(activated: true);
    expect(controller.drawClaimAvailable, isTrue);
    watch.millis = 1000;
    expect(await controller.claimDraw(), isFalse);
    expect(controller.result, '0-1');
    expect(controller.tree.headers['Termination'], 'Time forfeit');
    expect(controller.ply, 0);
    expect(pair(controller.clock.value), [0, 7000]);
  });
}
