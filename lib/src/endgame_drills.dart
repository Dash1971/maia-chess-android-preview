part of '../main.dart';

enum DrillProblem { engine, storage, position }

class DrillConfig {
  const DrillConfig({
    required this.kind,
    this.noPawns = false,
    this.elo = 1600,
    this.seconds = 30,
    this.increment = 0,
  });
  final EndgameKind kind;
  final bool noPawns;
  final int elo, seconds, increment;
  int get maiaSeconds => seconds == 0 ? 0 : seconds + 30;
  String get variant => EndgamePositions.variant(kind, noPawns);
  Map<String, Object> toJson() => {
    'kind': kind.name,
    'noPawns': noPawns,
    'elo': elo,
    'seconds': seconds,
    'increment': increment,
  };
  factory DrillConfig.fromJson(Map<String, dynamic> value) {
    final kind = EndgameKind.values.byName(value['kind'] as String);
    final elo = value['elo'],
        seconds = value['seconds'],
        increment = value['increment'];
    if (value['noPawns'] is! bool ||
        elo is! int ||
        elo < 600 ||
        elo > 2600 ||
        seconds is! int ||
        seconds < 0 ||
        seconds > 3600 ||
        increment is! int ||
        increment < 0 ||
        increment > 30) {
      throw const FormatException('Invalid drill settings');
    }
    return DrillConfig(
      kind: kind,
      noPawns: value['noPawns'] as bool,
      elo: elo,
      seconds: seconds,
      increment: seconds == 0 ? 0 : increment,
    );
  }
}

/// Uses the ordinary atomic-file writer in a separate directory. The distinct
/// type is never restored as a normal game or automatically put in Recent games.
class EndgameDrillStore {
  EndgameDrillStore({SessionRepository? repository}) : _override = repository;
  final SessionRepository? _override;
  Future<SessionRepository>? _backing;
  Future<SessionRepository> _openRepository() async {
    if (_override != null) return _override;
    // Resolve our own directory so a failed ordinary-session initializer cannot
    // poison every subsequent drill retry through its cached Future.
    final path = await maiaEngineChannel.invokeMethod<String>('dataDirectory');
    if (path == null) {
      throw const FileSystemException('Drill storage unavailable');
    }
    return SessionRepository(Directory('$path/endgame-drills'));
  }

  Future<SessionRepository> get _repository async {
    final pending = _backing ??= _openRepository();
    try {
      return await pending;
    } catch (_) {
      if (identical(_backing, pending)) _backing = null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> load() async {
    if (_override != null || ActiveSessionStore._usingRepository) {
      return (await _repository).load();
    }
    final text = (await SharedPreferences.getInstance()).getString(
      'endgameDrillSessionV1',
    );
    return text == null
        ? null
        : Map<String, dynamic>.from(jsonDecode(text) as Map);
  }

  Future<void> save(Map<String, Object?> value) async {
    if (_override != null || ActiveSessionStore._usingRepository) {
      await (await _repository).save({'schema': 1, ...value});
    } else if (!await (await SharedPreferences.getInstance()).setString(
      'endgameDrillSessionV1',
      jsonEncode(value),
    )) {
      throw const FileSystemException('Drill checkpoint unavailable');
    }
  }

  Future<void> clear() async {
    if (_override != null || ActiveSessionStore._usingRepository) {
      await (await _repository).discardActive();
    } else if (!await (await SharedPreferences.getInstance()).remove(
      'endgameDrillSessionV1',
    )) {
      throw const FileSystemException('Drill checkpoint unavailable');
    }
  }

  Future<void> archive(String id, Map<String, Object?> data) async =>
      (await ActiveSessionStore.repository).saveDrill(id, data);
}

class EndgameDrillController extends ChangeNotifier {
  EndgameDrillController({
    EndgameDrillStore? store,
    EndgamePositions? positions,
    Stopwatch Function()? clockFactory,
    this.evaluator,
    this.useMoveHistory = false,
    this.humanTiming = defaultHumanMoveTiming,
    Random? timingRandom,
    Future<void> Function(Duration)? responseDelay,
    this.sampling = const MaiaPlaySettings(),
  }) : store = store ?? EndgameDrillStore(),
       positions = positions ?? EndgamePositions(),
       clockFactory = clockFactory ?? Stopwatch.new,
       timingRandom = timingRandom ?? Random(),
       responseDelay =
           responseDelay ?? ((duration) => Future<void>.delayed(duration));
  final EndgameDrillStore store;
  final EndgamePositions positions;
  final Stopwatch Function() clockFactory;
  final Future<Float32List?> Function(List<String>, int)? evaluator;
  bool useMoveHistory;
  bool humanTiming;
  final Random timingRandom;
  final Future<void> Function(Duration) responseDelay;
  MaiaPlaySettings sampling;
  final MaiaInferenceScope _scope = MaiaInferenceScope();
  int _epoch = 0;
  bool _disposed = false, busy = false, thinking = false, paused = true;
  Object? _preparation;
  bool _preparing = false;
  bool get preparationCancelled => _preparing && _preparation == null;
  DrillProblem? problem;
  bool unsupportedCheckpoint = false;
  DrillConfig? config;
  EndgameStart? start;
  chess.Chess _game = chess.Chess();
  final List<String> _moves = [], _positions = [];
  final List<Map<String, dynamic>> _annotations = [];
  final List<String> _comments = [];
  List<RecordedVariation> variations = [];
  String? attemptId;
  DateTime? startedAt;
  String? playedOn;
  int _remaining = 0;
  int _maiaRemaining = 0;
  int _maiaInitialMillis = 0;
  String? _timeoutResult;
  Stopwatch? _turnClock;
  bool timedOut = false;
  bool clockActivated = false;
  bool get waitingForFirstMove => hasAttempt && !clockActivated && !finished;
  String get fen => _game.fen;
  List<String> get moves => List.unmodifiable(_moves);
  List<String> get history => List.unmodifiable(_positions);
  bool get hasAttempt => config != null;
  bool get playerWhite => start!.playerWhite;
  bool get playerTurn => (_game.turn == chess.Color.WHITE) == playerWhite;
  String? get result => naturalGameResult(_game) ?? _timeoutResult;
  bool get finished => timedOut || result != null;
  bool get success =>
      result == (playerWhite ? '1-0' : '0-1') ||
      (config?.kind.defending == true && result == '1/2-1/2');
  int get remainingMillis => _liveMillis(true);
  int get maiaRemainingMillis => _liveMillis(false);
  int get _activeMillis => playerTurn ? remainingMillis : maiaRemainingMillis;
  int _liveMillis(bool human) => max(
    0,
    (human ? _remaining : _maiaRemaining) -
        (!paused && playerTurn == human && !finished
            ? (_turnClock?.elapsedMilliseconds ?? 0)
            : 0),
  );
  bool get canMove =>
      hasAttempt && !busy && !paused && !thinking && !finished && playerTurn;
  bool get canTakeBack => hasAttempt && !busy && !finished && _moves.isNotEmpty;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _invalidate() {
    _epoch++;
    _scope.invalidate();
    thinking = false;
  }

  void _stopClock() {
    _remaining = remainingMillis;
    _maiaRemaining = maiaRemainingMillis;
    _turnClock?.stop();
    _turnClock = null;
  }

  void _startClock() {
    if (clockActivated && !paused && !finished && config!.seconds != 0) {
      _turnClock = clockFactory()..start();
    }
  }

  Future<Float32List?> _predict(List<String> history, int elo) =>
      evaluator != null
      ? evaluator!(history, elo)
      : MaiaInferenceQueue.predict({
          'tokens': MaiaEncoding.historicalTokens(
            history,
            useMoveHistory: useMoveHistory,
          ),
          'selfElo': elo,
          'opponentElo': elo,
        }, replaceableScope: _scope);
  static bool _validPolicy(Float32List? response) =>
      response != null &&
      response.length == 4352 &&
      response.every((value) => value.isFinite);

  Future<void> restore() async {
    try {
      final saved = await store.load();
      if (_disposed) return;
      if (saved == null) {
        if (!hasAttempt) {
          problem = null;
          unsupportedCheckpoint = false;
          _changed();
        }
        return;
      }
      if (saved.containsKey('version') && saved['version'] != 1) {
        throw UnsupportedSessionFormatException(
          'endgame-drill',
          saved['version'],
        );
      }
      if (saved['version'] != 1 || saved['type'] != 'endgame-drill') {
        throw const FormatException('Invalid drill checkpoint');
      }
      final restored = DrillConfig.fromJson(
        Map<String, dynamic>.from(saved['config'] as Map),
      );
      final root = saved['root'] as String;
      AnalysisSession.validateFen(root);
      final playerWhite = saved['playerWhite'];
      final remaining = saved['remainingMillis'];
      // Existing attempts keep their recorded clocks; the bonus applies to
      // fresh attempts. Legacy checkpoints used the same initial time.
      final maiaInitial = saved['maiaInitialMillis'] ?? restored.seconds * 1000;
      final maiaRemaining = saved['maiaRemainingMillis'] ?? maiaInitial;
      final id = saved['attemptId'];
      if (playerWhite is! bool ||
          (root.split(' ')[1] == 'w') != playerWhite ||
          remaining is! int ||
          remaining < 0 ||
          maiaInitial is! int ||
          (maiaInitial != restored.seconds * 1000 &&
              maiaInitial != restored.maiaSeconds * 1000) ||
          maiaRemaining is! int ||
          maiaRemaining < 0 ||
          id is! String ||
          !RegExp(r'^drill-[0-9]+-[0-9]+$').hasMatch(id) ||
          saved['timedOut'] is! bool) {
        throw const FormatException('Invalid drill checkpoint');
      }
      final replay = chess.Chess.fromFEN(root), roots = <String>[root];
      final moves = (saved['moves'] as List).cast<String>();
      final forced = saved['timeoutResult'];
      if (forced != null &&
          (!['1-0', '0-1', '1/2-1/2'].contains(forced) ||
              saved['timedOut'] != true)) {
        throw const FormatException('Invalid drill flag result');
      }
      final activated =
          saved['clockActivated'] ??
          (moves.isNotEmpty ||
              saved['timedOut'] == true ||
              remaining < restored.seconds * 1000);
      if (activated is! bool ||
          (!activated &&
              (moves.isNotEmpty ||
                  saved['timedOut'] == true ||
                  remaining != restored.seconds * 1000 ||
                  maiaRemaining != maiaInitial))) {
        throw const FormatException('Invalid drill clock state');
      }
      if (moves.length > 20000) throw const FormatException('Drill too long');
      for (final uci in moves) {
        final move = replay
            .generate_moves()
            .where((m) => MaiaEncoding.uci(m) == uci)
            .firstOrNull;
        if (replay.game_over || move == null) {
          throw const FormatException('Invalid drill move');
        }
        replay.move(move);
        roots.add(replay.fen);
      }
      final notes = (saved['annotations'] as List? ?? const [])
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      final branches = (saved['variations'] as List? ?? const [])
          .map(
            (v) =>
                RecordedVariation.fromJson(Map<String, dynamic>.from(v as Map)),
          )
          .toList();
      final restoredTime = DateTime.parse(saved['startedAt'] as String);
      _invalidate();
      _game = replay;
      config = restored;
      start = EndgameStart(root, saved['seedId'] as String, playerWhite);
      attemptId = id;
      startedAt = restoredTime;
      playedOn =
          GameHistory.fromJson({'version': 1, 'playedOn': saved['playedOn']})
              .playedOn ??
          GameHistory.started(restoredTime.toLocal()).playedOn;
      _moves
        ..clear()
        ..addAll(moves);
      _positions
        ..clear()
        ..addAll(roots);
      _annotations
        ..clear()
        ..addAll(
          List.generate(
            moves.length,
            (i) => i < notes.length ? notes[i] : <String, dynamic>{},
          ),
        );
      variations = branches;
      _comments
        ..clear()
        ..addAll((saved['comments'] as List? ?? const []).cast<String>());
      useMoveHistory = saved['useMoveHistory'] == true;
      sampling = MaiaPlaySettings.restore(
        saved['sampling'],
        fallbackTemperature: sampling.temperature,
        fallbackTopP: sampling.topP,
      );
      _remaining = remaining;
      _maiaRemaining = maiaRemaining;
      _maiaInitialMillis = maiaInitial;
      clockActivated = activated;
      _timeoutResult = saved['timedOut'] == true
          ? (forced as String? ?? timeoutGameResult(_game))
          : null;
      timedOut = saved['timedOut'] == true && naturalGameResult(_game) == null;
      paused = true;
      problem = null;
      unsupportedCheckpoint = false;
      for (final root
          in (saved['recent'] as List? ?? const []).whereType<String>().take(
            16,
          )) {
        positions.recent.add(root);
      }
      _changed();
    } catch (error, stack) {
      await _failure(DrillProblem.storage, error, stack);
    }
  }

  Map<String, Object?> _snapshot({
    DrillConfig? next,
    EndgameStart? root,
    String? id,
    DateTime? date,
  }) {
    final fresh = next != null;
    final cfg = next ?? config!, initial = root ?? start!;
    return {
      'version': 1,
      'type': 'endgame-drill',
      'config': cfg.toJson(),
      'root': initial.fen,
      'seedId': initial.seedId,
      'playerWhite': initial.playerWhite,
      'attemptId': id ?? attemptId,
      'startedAt': (date ?? startedAt!).toUtc().toIso8601String(),
      'playedOn': fresh ? GameHistory.started(date!).playedOn : playedOn,
      'remainingMillis': fresh ? cfg.seconds * 1000 : remainingMillis,
      'maiaInitialMillis': fresh ? cfg.maiaSeconds * 1000 : _maiaInitialMillis,
      'maiaRemainingMillis': fresh
          ? cfg.maiaSeconds * 1000
          : maiaRemainingMillis,
      'timedOut': fresh ? false : timedOut,
      'timeoutResult': fresh ? null : _timeoutResult,
      'clockActivated': fresh ? false : clockActivated,
      'moves': fresh ? <String>[] : List.of(_moves),
      'annotations': fresh
          ? <Object>[]
          : _annotations.map((n) => Map<String, dynamic>.of(n)).toList(),
      'variations': fresh
          ? <Object>[]
          : variations.map((v) => v.toJson()).toList(),
      'comments': fresh ? <String>[] : List.of(_comments),
      'recent': List.of(positions.recent),
      'useMoveHistory': useMoveHistory,
      'sampling': sampling.toJson(),
    };
  }

  Future<bool> newPosition(DrillConfig selection, {bool retry = false}) async {
    if (busy || _disposed || (retry && !hasAttempt)) return false;
    busy = true;
    _preparing = true;
    final preparation = Object();
    _preparation = preparation;
    _changed();
    await pause();
    if ((problem == DrillProblem.storage &&
            (hasAttempt || unsupportedCheckpoint)) ||
        _preparation != preparation ||
        _disposed) {
      busy = false;
      _preparing = false;
      _changed();
      return false;
    }
    problem = null;
    final epoch = ++_epoch;
    _changed();
    final previous = hasAttempt ? _snapshot() : null;
    var stage = DrillProblem.position;
    try {
      final cfg = retry ? config! : DrillConfig.fromJson(selection.toJson());
      final root = retry
          ? start!
          : positions.choose(cfg.kind, noPawns: cfg.noPawns);
      if (!validEndgameStart(root.fen)) {
        throw const FormatException('Invalid drill seed');
      }
      stage = DrillProblem.engine;
      // Warm the shared model before opening the board or starting the clock.
      final policy = await _predict([root.fen], cfg.elo);
      if (_disposed || epoch != _epoch) return false;
      if (!_validPolicy(policy)) throw StateError('Invalid Maia policy');
      stage = DrillProblem.storage;
      final date = DateTime.now(),
          id =
              'drill-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
      await store.save(_snapshot(next: cfg, root: root, id: id, date: date));
      if (_disposed || epoch != _epoch) {
        if (previous == null) {
          await store.clear();
        } else {
          await store.save(previous);
        }
        return false;
      }
      _game = chess.Chess.fromFEN(root.fen);
      config = cfg;
      start = root;
      attemptId = id;
      startedAt = date;
      playedOn = GameHistory.started(date).playedOn;
      timedOut = false;
      _timeoutResult = null;
      clockActivated = false;
      paused = false;
      _remaining = cfg.seconds * 1000;
      _maiaInitialMillis = cfg.maiaSeconds * 1000;
      _maiaRemaining = _maiaInitialMillis;
      _moves.clear();
      _positions
        ..clear()
        ..add(root.fen);
      _annotations.clear();
      _comments.clear();
      variations = [];
      _startClock();
      return true;
    } catch (error, stack) {
      await _failure(stage, error, stack);
      return false;
    } finally {
      busy = false;
      _preparing = false;
      _changed();
    }
  }

  void cancelPreparation() {
    _preparation = null;
    _invalidate();
    _changed();
  }

  Future<void> _failure(
    DrillProblem kind,
    Object error,
    StackTrace stack,
  ) async {
    _stopClock();
    paused = true;
    _invalidate();
    problem = kind;
    unsupportedCheckpoint = error is UnsupportedSessionFormatException;
    _changed();
    await AppDiagnostics.record('endgame-${kind.name}', error, stack);
  }

  Future<bool> checkpoint() async {
    if (!hasAttempt) return true;
    try {
      await store.save(_snapshot());
      if (problem == DrillProblem.storage) {
        problem = null;
        unsupportedCheckpoint = false;
        _changed();
      }
      return true;
    } catch (error, stack) {
      await _failure(DrillProblem.storage, error, stack);
      return false;
    }
  }

  Future<bool> retryStorage() async {
    if (busy || _disposed || problem != DrillProblem.storage) return false;
    busy = true;
    _changed();
    try {
      if (hasAttempt) return await checkpoint();
      await restore();
      return problem == null;
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> pause() async {
    if (!hasAttempt) return;
    _stopClock();
    paused = true;
    _invalidate();
    if (clockActivated &&
        config!.seconds > 0 &&
        _activeMillis == 0 &&
        result == null) {
      _flag();
    }
    _changed();
    await checkpoint();
  }

  Future<void> resume() async {
    if (!hasAttempt || busy || finished || _disposed || !paused) return;
    busy = true;
    final epoch = _epoch;
    final saved = await checkpoint();
    busy = false;
    if (!saved || epoch != _epoch || _disposed) {
      _changed();
      return;
    }
    problem = null;
    paused = false;
    _startClock();
    _changed();
    if (!playerTurn) unawaited(_reply());
  }

  void tick() {
    if (!hasAttempt ||
        !clockActivated ||
        paused ||
        finished ||
        config!.seconds == 0) {
      return;
    }
    if (_activeMillis <= 0) {
      _flag();
      unawaited(checkpoint());
    }
    _changed();
  }

  void _flag() {
    if (result != null) return;
    _stopClock();
    _timeoutResult = timeoutGameResult(_game);
    timedOut = true;
    paused = true;
    _invalidate();
  }

  bool premovePenalty = false;

  Future<bool> play(String uci, {bool premove = false}) async {
    if (!canMove) return false;
    final chosen = _game
        .generate_moves()
        .where((m) => MaiaEncoding.uci(m) == uci)
        .firstOrNull;
    if (chosen == null) return false;
    final remaining = moveClockRemaining(
      baseMillis: _remaining,
      liveMillis: remainingMillis,
      premove: premove,
      penalty: premovePenalty,
    );
    if (config!.seconds > 0 && remaining <= 0) {
      _remaining = 0;
      _flag();
      _changed();
      await checkpoint();
      return false;
    }
    _stopClock();
    _remaining = remaining;
    clockActivated = true;
    if (config!.seconds > 0) _remaining += config!.increment * 1000;
    _commit(chosen);
    _startClock();
    busy = true;
    _changed();
    final saved = await checkpoint();
    busy = false;
    _changed();
    if (saved && !paused && !finished) unawaited(_reply());
    return true;
  }

  void _commit(chess.Move move) {
    _moves.add(MaiaEncoding.uci(move));
    _game.move(move);
    _positions.add(_game.fen);
    _annotations.add({});
    if (finished) {
      paused = true;
      _turnClock?.stop();
    }
  }

  Future<void> _reply() async {
    if (!hasAttempt ||
        paused ||
        thinking ||
        playerTurn ||
        finished ||
        busy ||
        _disposed) {
      return;
    }
    final epoch = _epoch;
    thinking = true;
    _changed();
    try {
      final thinkingTimer = Stopwatch()..start();
      final response = await _predict(history, config!.elo);
      if (_disposed || epoch != _epoch || paused || finished) return;
      if (!_validPolicy(response)) throw StateError('Invalid Maia policy');
      final policy = sampling.forFen(fen);
      final move = MaiaEncoding.sampleLegalMove(
        _game,
        _game.generate_moves(),
        response!.toList(growable: false),
        temperature: policy.temperature,
        topP: policy.topP,
      );
      if (humanTiming) {
        final target = sampleHumanMoveTime(
          timingRandom,
          baseSeconds: 60,
          incrementSeconds: 0,
        );
        final delay = target - thinkingTimer.elapsed;
        if (delay > Duration.zero) await responseDelay(delay);
      }
      if (_disposed || epoch != _epoch || paused || finished) return;
      if (config!.seconds > 0 && maiaRemainingMillis <= 0) {
        tick();
        return;
      }
      _stopClock();
      if (config!.seconds > 0) _maiaRemaining += config!.increment * 1000;
      _commit(move);
      busy = true;
      final saved = await checkpoint();
      busy = false;
      if (_disposed || epoch != _epoch) return;
      thinking = false;
      if (saved && !paused && !finished) _startClock();
      _changed();
    } catch (error, stack) {
      if (!_disposed && epoch == _epoch) {
        busy = false;
        await _failure(DrillProblem.engine, error, stack);
        await checkpoint();
      }
    }
  }

  Future<void> takeBack() async {
    if (!canTakeBack) return;
    busy = true;
    await pause();
    if (problem == DrillProblem.storage || finished) {
      busy = false;
      _changed();
      return;
    }
    final old = _game.getHistory().cast<String>().toList();
    final oldNotes = List<Map<String, dynamic>>.of(_annotations);
    var count = 0;
    do {
      _game.undo();
      _moves.removeLast();
      _positions.removeLast();
      _annotations.removeLast();
      count++;
    } while (_moves.isNotEmpty && !playerTurn);
    variations = [
      ...variations,
      RecordedVariation(
        basePly: _moves.length,
        baseFen: fen,
        sanMoves: old.sublist(old.length - count),
        annotations: oldNotes.sublist(oldNotes.length - count),
      ),
    ];
    final saved = await checkpoint();
    busy = false;
    if (saved) {
      _changed();
      await resume();
    }
  }

  String get pgn {
    if (!hasAttempt) return '';
    final date = (playedOn ?? GameHistory.started(startedAt!).playedOn!)
        .replaceAll('-', '.');
    _game.set_header([
      'Event',
      'Mobile Maia Endgame Drill',
      'Site',
      'Mobile Maia',
      'Date',
      date,
      'White',
      playerWhite ? 'Player' : 'Maia ${config!.elo}',
      'Black',
      playerWhite ? 'Maia ${config!.elo}' : 'Player',
      'Result',
      result ?? '*',
      'SetUp',
      '1',
      'FEN',
      start!.fen,
      'TimeControl',
      config!.seconds == 0
          ? '-'
          : _maiaInitialMillis == config!.seconds * 1000
          ? '${config!.seconds}+${config!.increment}'
          : '?',
      'WhiteTimeControl',
      config!.seconds == 0
          ? '-'
          : '${playerWhite ? config!.seconds : _maiaInitialMillis ~/ 1000}+${config!.increment}',
      'BlackTimeControl',
      config!.seconds == 0
          ? '-'
          : '${playerWhite ? _maiaInitialMillis ~/ 1000 : config!.seconds}+${config!.increment}',
      'XMobileMaiaDrill',
      config!.kind.name,
      'XMobileMaiaDrillVariant',
      config!.variant,
      'XMobileMaiaDrillGoal',
      config!.kind.defending ? 'draw' : 'win',
      'XMobileMaiaDrillTimeSeconds',
      '${config!.seconds}',
      'XMobileMaiaDrillMaiaTimeSeconds',
      '${_maiaInitialMillis ~/ 1000}',
      'XMobileMaiaDrillIncrementSeconds',
      '${config!.increment}',
      'XMobileMaiaDrillOutcome',
      timedOut
          ? 'timeout'
          : finished
          ? (success ? 'success' : 'goal-not-reached')
          : 'in-progress',
    ]);
    return PgnVariationExporter.export(
      _game.pgn(),
      _game.getHistory().cast<String>(),
      variations,
      mainPositions: history,
      mainAnnotations: _annotations,
      startingComments: _comments,
      preserveEmptyMainline: true,
    );
  }

  Future<void> saveAnalysis(
    List<RecordedVariation> tree,
    String? analyzedPgn,
  ) async {
    if (analyzedPgn != null) {
      final parsed = dc.PgnGame.parsePgn(
        analyzedPgn,
        initHeaders: dc.PgnGame.emptyHeaders,
      );
      final line = parsed.moves.mainline().toList(),
          san = _game.getHistory().cast<String>();
      if (line.length == san.length &&
          List.generate(
            san.length,
            (i) => line[i].san == san[i],
          ).every((v) => v)) {
        _comments
          ..clear()
          ..addAll(parsed.comments);
        _annotations
          ..clear()
          ..addAll(
            line.map(
              (n) => {
                if (n.comments != null) 'comments': n.comments,
                if (n.startingComments != null)
                  'startingComments': n.startingComments,
                if (n.nags != null) 'nags': n.nags,
              },
            ),
          );
      }
    }
    variations = PgnVariationExporter.annotationsForMainline(
      _game.getHistory().cast<String>(),
      tree,
    );
    await checkpoint();
  }

  Future<bool> saveGame() async {
    if (!hasAttempt || busy) return false;
    busy = true;
    await pause();
    if (problem == DrillProblem.storage) {
      busy = false;
      _changed();
      return false;
    }
    _changed();
    try {
      await store.archive(attemptId!, {
        'schema': 1,
        'type': 'game',
        'recentState': result == null ? 'incomplete' : 'completed',
        'pgn': pgn,
        if (_timeoutResult != null) 'forcedResult': _timeoutResult,
        'playerIsWhite': playerWhite,
        'elo': config!.elo,
        'positions': history,
        'uciMoves': moves,
        'variations': variations.map((v) => v.toJson()).toList(),
        'timePreset': 'unlimited',
        'clockPaused': true,
        'maiaUseMoveHistory': useMoveHistory,
        'samplingStartedAt': startedAt!.toUtc().toIso8601String(),
      });
      return true;
    } catch (error, stack) {
      await _failure(DrillProblem.storage, error, stack);
      return false;
    } finally {
      busy = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _stopClock();
    _disposed = true;
    _invalidate();
    super.dispose();
  }
}
