import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chess/chess.dart' as chess;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const queenRoot = '7k/8/8/8/8/3Q4/8/4K3 w - - 0 1';

class MemoryDrillStore extends EndgameDrillStore {
  Map<String, dynamic>? data;
  final archives = <String, Map<String, Object?>>{};
  bool fail = false;
  int writes = 0;
  @override
  Future<Map<String, dynamic>?> load() async => data;
  @override
  Future<void> save(Map<String, Object?> value) async {
    if (fail) throw const FileSystemException('full');
    data = Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);
    writes++;
  }

  @override
  Future<void> clear() async {
    data = null;
  }

  @override
  Future<void> archive(String id, Map<String, Object?> data) async {
    if (fail) throw const FileSystemException('full');
    archives[id] = data;
  }
}

class ManualWatch extends Stopwatch {
  int millis = 0;
  bool running = false;
  @override
  int get elapsedMilliseconds => millis;
  @override
  Duration get elapsed => Duration(milliseconds: millis);
  @override
  void start() {
    running = true;
  }

  @override
  void stop() {
    running = false;
  }
}

class FixedPositions extends EndgamePositions {
  bool white = true;
  @override
  EndgameStart choose(EndgameKind kind, {required bool noPawns}) =>
      EndgameStart(
        transformEndgameFen(queenRoot, swap: !white),
        'fixture',
        white,
      );
}

Float32List policy({String? uci, String? fen}) {
  final values = Float32List(4352)..fillRange(0, 4352, -100);
  if (uci != null) {
    values[MaiaEncoding.moveIndex(uci, fen!.split(' ')[1] == 'b')] = 100;
  }
  return values;
}

Map<String, dynamic> checkpoint(
  DrillConfig config,
  String root, {
  List<String> moves = const [],
  bool timedOut = false,
  int remaining = 30000,
}) => {
  'version': 1,
  'type': 'endgame-drill',
  'config': config.toJson(),
  'root': root,
  'seedId': 'fixture',
  'playerWhite': root.split(' ')[1] == 'w',
  'attemptId': 'drill-1-1',
  'startedAt': '2026-11-29T00:00:00.000Z',
  'remainingMillis': remaining,
  'timedOut': timedOut,
  'moves': moves,
  'recent': [],
};
Future<void> flush() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryDrillStore store;
  late FixedPositions positions;
  late List<ManualWatch> watches;
  late EndgameDrillController c;
  const config = DrillConfig(
    kind: EndgameKind.queen,
    noPawns: true,
    seconds: 30,
    increment: 2,
  );
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = MemoryDrillStore();
    positions = FixedPositions();
    watches = [];
    c = EndgameDrillController(
      store: store,
      positions: positions,
      clockFactory: () {
        final watch = ManualWatch();
        watches.add(watch);
        return watch;
      },
      sampling: const MaiaPlaySettings(temperature: 0),
      evaluator: (history, elo) async => policy(uci: 'h8g8', fen: history.last),
    );
  });
  tearDown(() => c.dispose());
  test(
    'separate checkpoint; a new attempt never enters Recent games',
    () async {
      expect(await c.newPosition(config), true);
      expect(store.data!['type'], 'endgame-drill');
      expect(c.start!.fen, queenRoot);
      expect(c.playerWhite, true);
      expect(store.archives, isEmpty);
      expect(c.config!.seconds, 30);
      expect(c.remainingMillis, 30000);
      expect(c.pgn, contains('[TimeControl "-"]'));
      expect(c.pgn, contains('[FEN "$queenRoot"]'));
    },
  );
  test(
    'human time and increment only; Maia inference consumes no clock',
    () async {
      await c.newPosition(config);
      watches.last.millis = 1500;
      expect(c.remainingMillis, 28500);
      expect(await c.play('e1d2'), true);
      await flush();
      expect(c.moves, ['e1d2', 'h8g8']);
      expect(c.remainingMillis, 30500);
      expect(store.archives, isEmpty);
    },
  );
  test('invalid moves and repeated move taps earn no increment', () async {
    await c.newPosition(config);
    expect(await c.play('e1e8'), false);
    expect(c.remainingMillis, 30000);
    final first = c.play('e1d2'), second = c.play('e1d2');
    expect(await second, false);
    await first;
    await flush();
    expect(c.remainingMillis, 32000);
    expect(c.moves.length, 2);
  });
  test(
    'exact deadline rejects human move and retains PGN unfinished',
    () async {
      await c.newPosition(config);
      watches.last.millis = 30000;
      expect(await c.play('e1d2'), false);
      expect(c.timedOut, true);
      expect(c.moves, isEmpty);
      expect(c.success, false);
      expect(c.pgn, contains('[Result "*"]'));
      expect(c.pgn, contains('[XMobileMaiaDrillOutcome "timeout"]'));
    },
  );
  test(
    'move committed before deadline beats later clock notification',
    () async {
      await c.newPosition(config);
      watches.last.millis = 29999;
      expect(await c.play('e1d2'), true);
      await flush();
      c.tick();
      expect(c.timedOut, false);
      expect(c.remainingMillis, 2001);
    },
  );
  test('pause, background and recovery deduct no wall time', () async {
    await c.newPosition(config);
    watches.last.millis = 4200;
    await c.pause();
    watches.last.millis = 900000;
    c.tick();
    expect(c.remainingMillis, 25800);
    final recovered = EndgameDrillController(store: store);
    addTearDown(recovered.dispose);
    await recovered.restore();
    expect(recovered.paused, true);
    expect(recovered.remainingMillis, 25800);
    expect(recovered.config!.variant, 'bare');
    expect(recovered.playerWhite, true);
  });
  test(
    'Retry keeps exact root, color and config but gets a new attempt ID',
    () async {
      await c.newPosition(config);
      final id = c.attemptId;
      await c.play('e1d2');
      await flush();
      positions.white = false;
      await c.newPosition(
        const DrillConfig(kind: EndgameKind.philidor, elo: 2600),
        retry: true,
      );
      expect(c.start!.fen, queenRoot);
      expect(c.playerWhite, true);
      expect(c.config!.kind, EndgameKind.queen);
      expect(c.attemptId, isNot(id));
      expect(c.moves, isEmpty);
      expect(c.remainingMillis, 30000);
    },
  );
  test('New position reassigns color and clears inference history', () async {
    await c.newPosition(config);
    await c.play('e1d2');
    await flush();
    positions.white = false;
    expect(await c.newPosition(config), true);
    expect(c.playerWhite, false);
    expect(c.history, [transformEndgameFen(queenRoot, swap: true)]);
    expect(c.moves, isEmpty);
  });
  test(
    'explicit Save updates one archive; subsequent retries do not auto-save',
    () async {
      await c.newPosition(config);
      expect(await c.saveGame(), true);
      expect(await c.saveGame(), true);
      expect(store.archives.length, 1);
      expect(store.archives.values.single['timePreset'], 'unlimited');
      expect(store.archives.values.single['recentState'], 'incomplete');
      await c.newPosition(config, retry: true);
      expect(store.archives.length, 1);
    },
  );
  test(
    'storage failure pauses and retains previous recoverable position',
    () async {
      await c.newPosition(config);
      final before = store.data!['attemptId'];
      store.fail = true;
      expect(await c.newPosition(config), false);
      expect(c.attemptId, before);
      expect(c.paused, true);
      expect(c.problem, DrillProblem.storage);
      expect(store.data!['attemptId'], before);
      store.fail = false;
      await c.resume();
      expect(c.problem, isNull);
      expect(c.paused, false);
    },
  );
  test('takeback does not refund time or increments', () async {
    await c.newPosition(config);
    watches.last.millis = 1500;
    await c.play('e1d2');
    await flush();
    watches.last.millis = 500;
    await c.takeBack();
    expect(c.moves, isEmpty);
    expect(c.remainingMillis, 30000);
    expect(c.variations.single.sanMoves.length, 2);
  });
  test('Unlimited never times out or earns increments', () async {
    await c.newPosition(
      const DrillConfig(kind: EndgameKind.queen, seconds: 0, increment: 30),
    );
    c.tick();
    expect(c.remainingMillis, 0);
    expect(c.finished, false);
    await c.play('e1d2');
    await flush();
    expect(c.remainingMillis, 0);
    expect(c.timedOut, false);
  });
  test('canceled warmup cannot write a new checkpoint', () async {
    final response = Completer<Float32List?>();
    final slow = EndgameDrillController(
      store: store,
      positions: positions,
      evaluator: (_, _) => response.future,
    );
    addTearDown(slow.dispose);
    final future = slow.newPosition(config);
    await flush();
    expect(slow.busy, true);
    slow.cancelPreparation();
    response.complete(policy());
    expect(await future, false);
    expect(store.data, isNull);
    expect(slow.hasAttempt, false);
  });
  test('paused Maia reply cannot commit into the current attempt', () async {
    final response = Completer<Float32List?>();
    var calls = 0;
    final slow = EndgameDrillController(
      store: store,
      positions: positions,
      evaluator: (_, _) =>
          ++calls == 1 ? Future.value(policy()) : response.future,
    );
    addTearDown(slow.dispose);
    await slow.newPosition(config);
    await slow.play('e1d2');
    await flush();
    expect(slow.thinking, true);
    await slow.pause();
    response.complete(policy());
    await flush();
    expect(slow.moves, ['e1d2']);
    expect(slow.paused, true);
  });
  test('invalid engine output retains attempt and enables retry', () async {
    final broken = EndgameDrillController(
      store: store,
      positions: positions,
      evaluator: (_, _) async => Float32List(4),
    );
    addTearDown(broken.dispose);
    expect(await broken.newPosition(config), false);
    expect(broken.problem, DrillProblem.engine);
    expect(store.data, isNull);
  });
  for (final kind in [EndgameKind.queen, EndgameKind.philidor]) {
    test(
      '${kind.name}: actual draw, not survival count, decides goal',
      () async {
        store.data = checkpoint(
          DrillConfig(kind: kind, seconds: 30),
          '7k/8/8/8/8/3b4/2K5/8 w - - 0 1',
        );
        await c.restore();
        await c.resume();
        await c.play('c2d3');
        expect(c.result, '1/2-1/2');
        expect(c.success, kind == EndgameKind.philidor);
        expect(c.pgn, contains('[Result "1/2-1/2"]'));
      },
    );
  }
  test(
    'checkmate is success; promotion and material changes alone are not',
    () async {
      store.data = checkpoint(config, '7k/5K2/6Q1/8/8/8/8/8 w - - 0 1');
      await c.restore();
      await c.resume();
      await c.play('g6g7');
      expect(c.result, '1-0');
      expect(c.success, true);
      expect(await c.saveGame(), true);
      expect(store.archives.values.single['recentState'], 'completed');
    },
  );
  test('malformed replay and foreign PGNs cannot start training', () async {
    store.data = checkpoint(config, queenRoot, moves: ['e1e8']);
    await c.restore();
    expect(c.hasAttempt, false);
    expect(c.problem, DrillProblem.storage);
    store.data = {'version': 1, 'type': 'game', 'pgn': '1. e4 *'};
    await c.restore();
    expect(c.hasAttempt, false);
  });
  test('recovered PGN retains the original calendar date', () async {
    await c.newPosition(config);
    await c.pause();
    store.data!['playedOn'] = '2026-11-29';
    store.data!['startedAt'] = '2026-11-28T15:05:00.000Z';
    final restored = EndgameDrillController(store: store);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.pgn, contains('[Date "2026.11.29"]'));
  });
  test('repeated Start during warmup is rejected', () async {
    final ready = Completer<Float32List?>();
    var calls = 0;
    final preparing = EndgameDrillController(
      store: store,
      positions: positions,
      evaluator: (_, _) {
        calls++;
        return ready.future;
      },
    );
    addTearDown(preparing.dispose);
    final first = preparing.newPosition(config);
    expect(await preparing.newPosition(config), false);
    ready.complete(policy());
    expect(await first, true);
    expect(calls, 1);
  });
  test(
    'analysis restores initial evaluation, graph scores and move markings',
    () async {
      await c.newPosition(config);
      await c.play('e1d2');
      await flush();
      await c.pause();
      final parsed = dc.PgnGame.parsePgn(
        c.pgn,
        initHeaders: dc.PgnGame.emptyHeaders,
      );
      final line = parsed.moves.mainline().toList();
      line[0].comments = ['[%eval 0.42]', 'own note'];
      line[0].nags = [3];
      line[1].comments = ['[%eval 0.51]'];
      final analyzed = dc.PgnGame(
        headers: parsed.headers,
        moves: parsed.moves,
        comments: ['[%eval 0.10]'],
      ).makePgn();
      await c.saveAnalysis(PgnVariationExporter.parseTree(analyzed), analyzed);
      final restored = EndgameDrillController(store: store);
      addTearDown(restored.dispose);
      await restored.restore();
      final analysis = PgnAnalysisAnnotations.read(restored.pgn);
      expect(analysis.scores!.map((s) => s.evaluation), [10, 42, 51]);
      expect(
        analysis.classifications.single.classification,
        MoveClassification.brilliant,
      );
      expect(restored.pgn, contains('own note'));
    },
  );
  test('PGN uses actual assigned colors, root and ordinary parser-compatible headers', () async {
    positions.white = false;
    await c.newPosition(config);
    final parsed = AnalysisSession.fromPgn(c.pgn);
    expect(parsed.positions.first, c.start!.fen);
    expect(parsed.uciMoves, isEmpty);
    final game = chess.Chess.fromFEN(parsed.positions.first);
    expect(game.turn, chess.Color.BLACK);
    expect(c.pgn, contains('[White "Maia 1600"]'));
    expect(c.pgn, contains('[Black "Player"]'));
  });
}
