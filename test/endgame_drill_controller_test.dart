import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chess/chess.dart' as chess;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'human_timing_test.dart' show SequenceRandom;

const queenRoot = '7k/8/8/8/8/3Q4/8/4K3 w - - 0 1';

class MemoryDrillStore extends EndgameDrillStore {
  Map<String, dynamic>? data;
  final archives = <String, Map<String, Object?>>{};
  bool fail = false;
  bool failLoad = false;
  int writes = 0;
  @override
  Future<Map<String, dynamic>?> load() async {
    if (failLoad) throw const FileSystemException('unreadable');
    return data;
  }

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
      responseDelay: (_) async {},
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
  for (final white in [false, true]) {
    for (final seconds in [0, 1, 30, 120, 3600]) {
      test(
        'Maia starts with 30 extra seconds for $seconds seconds, White=$white',
        () async {
          positions.white = white;
          final cfg = DrillConfig(
            kind: EndgameKind.queen,
            seconds: seconds,
            increment: 2,
          );
          await c.newPosition(cfg);
          final maiaMillis = seconds == 0 ? 0 : (seconds + 30) * 1000;
          expect(c.remainingMillis, seconds * 1000);
          expect(c.maiaRemainingMillis, maiaMillis);
          expect(store.data!['maiaInitialMillis'], maiaMillis);
          expect(store.data!['maiaRemainingMillis'], maiaMillis);
          expect(c.waitingForFirstMove, true);
          expect(watches, isEmpty);
          final pgn = c.pgn;
          expect(
            pgn,
            contains(
              '[XMobileMaiaDrillMaiaTimeSeconds "${maiaMillis ~/ 1000}"]',
            ),
          );
          if (seconds > 0) {
            expect(
              pgn,
              contains(
                '[WhiteTimeControl "${white ? seconds : seconds + 30}+2"]',
              ),
            );
            expect(
              pgn,
              contains(
                '[BlackTimeControl "${white ? seconds + 30 : seconds}+2"]',
              ),
            );
          } else {
            expect(pgn, contains('[TimeControl "-"]'));
            expect(pgn, contains('[WhiteTimeControl "-"]'));
            expect(pgn, contains('[BlackTimeControl "-"]'));
          }
          expect(AnalysisSession.fromPgn(pgn).positions.first, c.start!.fen);
          await c.newPosition(cfg, retry: true);
          expect(c.maiaRemainingMillis, maiaMillis);
        },
      );
    }
  }
  test('bonus survives save, pause and repeated recovery without being granted again', () async {
    await c.newPosition(config);
    await c.pause();
    await c.restore();
    expect(c.maiaRemainingMillis, 60000);
    await c.resume();
    await c.play('e1d2');
    await flush();
    expect(
      c.maiaRemainingMillis,
      62000,
    ); // The same +2 increment as the player.
    await c.pause();
    for (var i = 0; i < 3; i++) {
      await c.restore();
      expect(c.maiaRemainingMillis, 62000);
      await c.checkpoint();
    }
    await c.resume();
    await c.takeBack();
    expect(c.maiaRemainingMillis, 62000); // Takeback never resets either clock.
    expect(c.clockActivated, true);
    await c.newPosition(config);
    expect(c.remainingMillis, 30000);
    expect(c.maiaRemainingMillis, 60000);
  });
  test(
    'legacy ready and played checkpoints retain their original Maia clocks',
    () async {
      store.data = checkpoint(config, queenRoot);
      await c.restore();
      expect(c.problem, isNull);
      expect(c.maiaRemainingMillis, 30000);
      await c.checkpoint();
      expect(store.data!['maiaInitialMillis'], 30000);
      await c.restore();
      expect(c.maiaRemainingMillis, 30000);
      store.data = {
        ...checkpoint(config, queenRoot, moves: ['e1d2']),
        'maiaRemainingMillis': 17000,
      };
      await c.restore();
      expect(c.problem, isNull);
      expect(c.maiaRemainingMillis, 17000);
      expect(c.pgn, contains('[BlackTimeControl "30+2"]'));
      await c.newPosition(config, retry: true);
      expect(c.maiaRemainingMillis, 60000);
    },
  );
  test(
    'invalid initial Maia time cannot restore an unstarted attempt',
    () async {
      store.data = {
        ...checkpoint(config, queenRoot),
        'maiaInitialMillis': 61000,
        'maiaRemainingMillis': 61000,
        'clockActivated': false,
      };
      await c.restore();
      expect(c.hasAttempt, false);
      expect(c.problem, DrillProblem.storage);
    },
  );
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
      expect(c.waitingForFirstMove, true);
      expect(watches, isEmpty);
      expect(c.pgn, contains('[TimeControl "?"]'));
      expect(c.pgn, contains('[WhiteTimeControl "30+2"]'));
      expect(c.pgn, contains('[BlackTimeControl "60+2"]'));
      expect(c.pgn, contains('[FEN "$queenRoot"]'));
    },
  );
  test(
    'each side receives its own increment and spends only its own time',
    () async {
      await c.newPosition(config);
      await c.play('e1d2');
      await flush();
      expect(c.remainingMillis, 32000);
      watches.last.millis = 1500;
      expect(c.remainingMillis, 30500);
      expect(await c.play('d2c3'), true);
      await flush();
      expect(c.moves.take(2), ['e1d2', 'h8g8']);
      expect(c.remainingMillis, 32500);
      expect(store.archives, isEmpty);
    },
  );

  for (final penalty in [false, true]) {
    for (final premove in [false, true]) {
      for (final seconds in [0, 30]) {
        test(
          'drill move clock penalty=$penalty premove=$premove seconds=$seconds',
          () async {
            await c.newPosition(
              DrillConfig(
                kind: EndgameKind.queen,
                noPawns: true,
                seconds: seconds,
                increment: 2,
              ),
            );
            c.premovePenalty = penalty;
            await c.play('e1d2');
            await flush();
            if (seconds > 0) watches.last.millis = 17;
            expect(await c.play('d2c3', premove: premove), isTrue);
            await flush();
            expect(
              c.remainingMillis,
              seconds == 0 ? 0 : 34000 - (premove && penalty ? 100 : 17),
            );
          },
        );
      }
    }
  }
  test('premove penalty can flag before committing a drill move', () async {
    store.data = checkpoint(config, queenRoot, remaining: 50);
    await c.restore();
    c.premovePenalty = true;
    await c.resume();
    expect(await c.play('e1d2', premove: true), isFalse);
    expect(c.timedOut, isTrue);
    expect(c.remainingMillis, 0);
    expect(c.moves, isEmpty);
    expect(store.data!['timedOut'], isTrue);
  });
  test('invalid moves and repeated move taps earn no increment', () async {
    await c.newPosition(config);
    expect(await c.play('e1e8'), false);
    expect(c.clockActivated, false);
    expect(watches, isEmpty);
    expect(c.remainingMillis, 30000);
    final first = c.play('e1d2'), second = c.play('e1d2');
    expect(await second, false);
    await first;
    await flush();
    expect(c.remainingMillis, 32000);
    expect(c.moves.length, 2);
  });
  for (final white in [true, false]) {
    test(
      'first legal move activates the clock with player White=$white',
      () async {
        positions.white = white;
        await c.newPosition(config);
        c.tick();
        expect(watches, isEmpty);
        expect(c.remainingMillis, 30000);
        expect(c.waitingForFirstMove, true);
        expect(await c.play('a1a8'), false);
        expect(c.clockActivated, false);
        final move = chess.Chess.fromFEN(c.fen).generate_moves().first;
        expect(await c.play(MaiaEncoding.uci(move)), true);
        expect(c.clockActivated, true);
        expect(c.waitingForFirstMove, false);
        await flush();
        expect(c.remainingMillis, 32000);
      },
    );
  }
  test(
    'pause and recovery before the first move keep inspection untimed',
    () async {
      await c.newPosition(config);
      await c.pause();
      expect(store.data!['clockActivated'], false);
      await c.restore();
      await c.resume();
      c.tick();
      expect(c.waitingForFirstMove, true);
      expect(c.remainingMillis, 30000);
      expect(watches, isEmpty);
      await c.play('e1d2');
      await flush();
      expect(c.clockActivated, true);
      expect(watches.last.running, true);
    },
  );
  test(
    'both clocks activate on the first move; inference uses only Maia time',
    () async {
      final reply = Completer<Float32List?>();
      var calls = 0;
      final slow = EndgameDrillController(
        responseDelay: (_) async {},
        store: store,
        positions: positions,
        clockFactory: () {
          final watch = ManualWatch();
          watches.add(watch);
          return watch;
        },
        evaluator: (_, _) =>
            ++calls == 1 ? Future.value(policy()) : reply.future,
      );
      addTearDown(slow.dispose);
      await slow.newPosition(config);
      await slow.play('e1d2');
      await flush();
      expect(slow.clockActivated, true);
      expect(slow.thinking, true);
      expect(slow.remainingMillis, 32000);
      expect(watches.length, 1);
      watches.last.millis = 900;
      expect(slow.maiaRemainingMillis, 59100);
      reply.complete(policy(uci: 'h8g8', fen: slow.fen));
      await flush();
      watches.last.millis = 700;
      expect(slow.remainingMillis, 31300);
      expect(slow.maiaRemainingMillis, 61100);
    },
  );
  test(
    'exact deadline rejects the move and applies the normal flag result',
    () async {
      await c.newPosition(config);
      await c.play('e1d2');
      await flush();
      watches.last.millis = 32000;
      expect(await c.play('d2c3'), false);
      expect(c.timedOut, true);
      expect(c.moves, ['e1d2', 'h8g8']);
      expect(c.success, false);
      expect(c.result, "1/2-1/2"); // Maia has only a king.
      expect(c.pgn, contains('[Result "1/2-1/2"]'));
      expect(c.pgn, contains('[XMobileMaiaDrillOutcome "timeout"]'));
    },
  );
  for (final white in [true, false]) {
    test(
      'Maia can flag with player White=$white; stale inference cannot commit',
      () async {
        positions.white = white;
        final pending = Completer<Float32List?>();
        var calls = 0;
        final timed = EndgameDrillController(
          store: store,
          positions: positions,
          responseDelay: (_) async {},
          clockFactory: () {
            final w = ManualWatch();
            watches.add(w);
            return w;
          },
          evaluator: (_, _) =>
              ++calls == 2 ? pending.future : Future.value(policy()),
        );
        addTearDown(timed.dispose);
        await timed.newPosition(config);
        final move = chess.Chess.fromFEN(timed.fen).generate_moves().first;
        await timed.play(MaiaEncoding.uci(move));
        await flush();
        watches.last.millis = 30000;
        timed.tick();
        expect(timed.timedOut, false);
        expect(timed.maiaRemainingMillis, 30000);
        watches.last.millis = 60000;
        timed.tick();
        expect(timed.timedOut, true);
        expect(timed.result, white ? '1-0' : '0-1');
        expect(timed.success, true);
        expect(timed.maiaRemainingMillis, 0);
        expect(timed.remainingMillis, 32000);
        await flush();
        expect(await timed.saveGame(), true);
        expect(store.archives.values.single['forcedResult'], timed.result);
        expect(store.archives.values.single['recentState'], 'completed');
        await timed.restore();
        expect(timed.timedOut, true);
        expect(timed.result, white ? '1-0' : '0-1');
        await timed.newPosition(config);
        pending.complete(policy());
        await flush();
        expect(timed.moves, isEmpty);
        expect(timed.waitingForFirstMove, true);
      },
    );
  }
  for (final enabled in [false, true]) {
    test(
      'Human move timing=$enabled uses bullet pacing and charges Maia delay',
      () async {
        final random = SequenceRandom([0.0, 0.0, 0.0, 0.0]);
        final delayed = Completer<void>();
        Duration? requested;
        final paced = EndgameDrillController(
          store: store,
          positions: positions,
          humanTiming: enabled,
          timingRandom: random,
          clockFactory: () {
            final w = ManualWatch();
            watches.add(w);
            return w;
          },
          evaluator: (_, _) async =>
              policy(uci: 'h8g8', fen: '7k/8/8/8/8/3Q4/3K4/8 b - - 0 1'),
          responseDelay: (duration) {
            requested = duration;
            return delayed.future;
          },
        );
        addTearDown(paced.dispose);
        // Use the same bullet pacing even when the exercise itself is two minutes.
        await paced.newPosition(
          const DrillConfig(
            kind: EndgameKind.queen,
            seconds: 120,
            increment: 2,
          ),
        );
        await paced.play('e1d2');
        await flush();
        if (enabled) {
          expect(random.calls, 4);
          expect(requested, isNotNull);
          expect(requested!.inMilliseconds, inInclusiveRange(1, 3000));
          expect(paced.moves, ['e1d2']); // Queue premoves during this window.
          expect(paced.thinking, true);
          watches.last.millis = 900;
          expect(paced.maiaRemainingMillis, 149100);
          expect(paced.remainingMillis, 122000);
          await paced.pause();
          delayed.complete();
          await flush();
          expect(paced.moves, [
            'e1d2',
          ]); // A paused response is never published.
          expect(paced.maiaRemainingMillis, 149100);
        } else {
          expect(random.calls, 0);
          expect(requested, isNull);
          expect(paced.moves, ['e1d2', 'h8g8']);
          expect(paced.maiaRemainingMillis, 152000);
        }
      },
    );
  }
  test(
    'move committed before deadline beats later clock notification',
    () async {
      await c.newPosition(config);
      await c.play('e1d2');
      await flush();
      watches.last.millis = 31999;
      expect(await c.play('d2c3'), true);
      await flush();
      c.tick();
      expect(c.timedOut, false);
      expect(c.remainingMillis, 2001);
    },
  );
  test('pause, background and recovery deduct no wall time', () async {
    await c.newPosition(config);
    await c.play('e1d2');
    await flush();
    watches.last.millis = 4200;
    await c.pause();
    watches.last.millis = 900000;
    c.tick();
    expect(c.remainingMillis, 27800);
    final recovered = EndgameDrillController(
      responseDelay: (_) async {},
      store: store,
    );
    addTearDown(recovered.dispose);
    await recovered.restore();
    expect(recovered.paused, true);
    expect(recovered.remainingMillis, 27800);
    expect(recovered.clockActivated, true);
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
      expect(c.waitingForFirstMove, true);
      expect(store.data!['clockActivated'], false);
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
    expect(c.waitingForFirstMove, true);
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
  test(
    'failed first save can retry Start without recreating the controller',
    () async {
      store.fail = true;
      expect(await c.newPosition(config), false);
      expect(c.hasAttempt, false);
      expect(c.problem, DrillProblem.storage);
      store.fail = false;
      expect(await c.newPosition(config), true);
      expect(c.problem, isNull);
      expect(store.data!['attemptId'], c.attemptId);
      expect(store.archives, isEmpty);
    },
  );
  test(
    'explicit Start replaces an invalid drill only after a successful save',
    () async {
      final invalid = {
        'version': 1,
        'type': 'endgame-drill',
        'config': 'corrupt',
      };
      store.data = Map.of(invalid);
      await c.restore();
      expect(c.hasAttempt, false);
      expect(c.problem, DrillProblem.storage);
      store.fail = true;
      expect(await c.newPosition(config), false);
      expect(store.data, invalid);
      store.fail = false;
      expect(await c.newPosition(config), true);
      expect(c.problem, isNull);
      expect(store.archives, isEmpty);
    },
  );
  test(
    'an unsupported checkpoint stays untouched after Retry or Start',
    () async {
      final future = {'version': 99, 'type': 'endgame-drill'};
      store.data = Map.of(future);
      await c.restore();
      expect(c.unsupportedCheckpoint, true);
      expect(await c.retryStorage(), false);
      expect(await c.newPosition(config), false);
      expect(store.data, future);
      expect(store.writes, 0);
    },
  );
  test(
    'storage Retry preserves the in-memory attempt when checkpointing fails',
    () async {
      await c.newPosition(config);
      final id = c.attemptId;
      store.fail = true;
      await c.pause();
      expect(await c.retryStorage(), false);
      expect(c.attemptId, id);
      expect(c.paused, true);
      expect(c.problem, DrillProblem.storage);
      store.fail = false;
      expect(await c.retryStorage(), true);
      expect(c.attemptId, id);
      expect(c.paused, true);
      expect(c.problem, isNull);
    },
  );
  test(
    'a missing checkpoint version is corrupt rather than a newer format',
    () async {
      store.data = {'type': 'endgame-drill'};
      await c.restore();
      expect(c.problem, DrillProblem.storage);
      expect(c.unsupportedCheckpoint, false);
      expect(await c.newPosition(config), true);
      expect(c.problem, isNull);
    },
  );
  test('takeback does not refund time or increments', () async {
    await c.newPosition(config);
    await c.play('e1d2');
    await flush();
    watches.last.millis = 2000;
    await c.takeBack();
    expect(c.moves, isEmpty);
    expect(c.remainingMillis, 30000);
    expect(c.clockActivated, true);
    expect(c.waitingForFirstMove, false);
    watches.last.millis = 1000;
    expect(c.remainingMillis, 29000);
    expect(c.variations.single.sanMoves.length, 2);
    await c.pause();
    await c.restore();
    await c.resume();
    expect(c.moves, isEmpty);
    expect(c.clockActivated, true);
    expect(c.waitingForFirstMove, false);
    watches.last.millis = 1000;
    expect(c.remainingMillis, 28000);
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
      responseDelay: (_) async {},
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
      responseDelay: (_) async {},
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
      responseDelay: (_) async {},
      store: store,
      positions: positions,
      evaluator: (_, _) async => Float32List(4),
    );
    addTearDown(broken.dispose);
    expect(await broken.newPosition(config), false);
    expect(broken.problem, DrillProblem.engine);
    expect(store.data, isNull);
  });
  for (final kind in [
    EndgameKind.queen,
    EndgameKind.philidor,
    EndgameKind.pawnWin,
    EndgameKind.pawnDraw,
  ]) {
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
        expect(c.success, kind.defending);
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
  test(
    'malformed saved clock/flag state cannot partially restore an attempt',
    () async {
      for (final changes in [
        {'timeoutResult': 'invalid', 'timedOut': true},
        {'timeoutResult': '1-0', 'timedOut': false},
        {'clockActivated': false, 'maiaRemainingMillis': 1},
      ]) {
        store.data = {...checkpoint(config, queenRoot), ...changes};
        await c.restore();
        expect(c.hasAttempt, false);
        expect(c.problem, DrillProblem.storage);
      }
    },
  );
  test('pawn draw drill accepts a real pawn-ending draw or a win', () async {
    const cfg = DrillConfig(kind: EndgameKind.pawnDraw, seconds: 120);
    store.data = checkpoint(
      cfg,
      '8/8/8/8/8/2k5/2P5/K7 b - - 0 1',
      remaining: 120000,
    );
    await c.restore();
    await c.resume();
    await c.play('c3c2');
    expect(c.result, '1/2-1/2');
    expect(c.success, true);
    store.data = checkpoint(
      cfg,
      '8/8/8/8/8/2k5/p7/2K5 b - - 0 1',
      remaining: 120000,
    );
    await c.restore();
    await c.resume();
    await c.play('a2a1q');
    expect(c.result, '0-1');
    expect(c.success, true);
    expect(c.pgn, contains('[XMobileMaiaDrillGoal "draw"]'));
  });
  test('expired pawn-draw practice is not a held draw', () async {
    store.data = checkpoint(
      const DrillConfig(kind: EndgameKind.pawnDraw),
      '8/8/8/8/8/2k5/2P5/K7 b - - 0 1',
      remaining: 1,
    );
    await c.restore();
    await c.resume();
    watches.last.millis = 1;
    c.tick();
    expect(c.timedOut, true);
    expect(c.success, false);
    expect(c.result, '1-0');
    expect(c.pgn, contains('[Result "1-0"]'));
  });
  test('recovered PGN retains the original calendar date', () async {
    await c.newPosition(config);
    await c.pause();
    store.data!['playedOn'] = '2026-11-29';
    store.data!['startedAt'] = '2026-11-28T15:05:00.000Z';
    final restored = EndgameDrillController(
      responseDelay: (_) async {},
      store: store,
    );
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.pgn, contains('[Date "2026.11.29"]'));
  });
  test('repeated Start during warmup is rejected', () async {
    final ready = Completer<Float32List?>();
    var calls = 0;
    final preparing = EndgameDrillController(
      responseDelay: (_) async {},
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
      final restored = EndgameDrillController(
        responseDelay: (_) async {},
        store: store,
      );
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
