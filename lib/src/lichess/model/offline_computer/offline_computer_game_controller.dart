// Ported from Lichess Mobile d675ab834b246d1fffdb8b4e7ee770738929533d.
// GPL-3.0; source and adaptation inventory: ../../UPSTREAM.md.
part of '../../../../main.dart';

enum _GameEnding { natural, claimed, agreed, resigned, timeout, recorded }

/// One native tree, clock and command lifetime for normal games and drills.
///
/// Retains upstream's start/load/move/ending/takeback command ownership. Maia's
/// model, physical delivery and repository boundaries belong to this same
/// lifetime; the page renders it and presents choices.
class GameController extends ChangeNotifier {
  GameController({
    Stopwatch Function()? clockFactory,
    this.drill,
    Random? humanTimingRandom,
    this.maiaEvaluator,
    BoardConnectionLease? startingBoardLease,
    ElectronicBoardTransport? transport,
    this.returnToPrevious = false,
  }) : _clockFactory = clockFactory ?? Stopwatch.new,
       _timingRandom = humanTimingRandom ?? Random(),
       _hasStartingBoardLease = startingBoardLease != null {
    _boardLease =
        startingBoardLease ??
        BoardConnectionSession.forTransport(transport ?? ChessnutPlatformTransport.instance)
            .lease();
    _chessnut = _boardLease;
    _chessnutLeds = ChessnutLedController(_chessnut);
    _boardLease.onSuspended = _suspendBoardOwnership;
    _useChessnutGo = startingBoardLease != null;
    clock = LocalGameClock(clockFactory: clockFactory, onFlag: _onFlag);
  }

  late final ElectronicBoardTransport _chessnut;
  late final ChessnutLedController _chessnutLeds;
  StreamSubscription<ElectronicBoardEvent>? _chessnutSubscription;
  ElectronicBoardConnectionState _chessnutState = ElectronicBoardConnectionState.disconnected;
  _PlayMessage _chessnutMessage = _PlayMessage.chessnutIsDisconnected;
  BoardKind _boardKind = BoardKind.chessnut;
  String? _selectedBoardId;
  String? _boardConnectionSession;
  final Set<String> _retiredBoardSessions = {};
  final SquareOffDecoder _squareOffDecoder = SquareOffDecoder();
  String? _deferredSquareOffMove;
  int _boardInteractionEpoch = 0;
  bool _boardSetupConfirmed = false;
  BoardProblem? _boardProblem;
  String? _chessnutDeviceName;
  BoardKind? _boardNameKind;
  int? _chessnutBatteryPercent;
  bool _chessnutCharging = false;
  Map<String, String>? _chessnutPosition;
  late final BoardConnectionLease _boardLease;
  bool _useChessnutGo = false;
  bool _chessnutSoundsEnabled = true;
  bool _chessnutGameActive = false;
  int _chessnutConnectionGeneration = 0;
  bool _chessnutTakebackRestoreActive = false;
  bool _chessnutResetPending = false;
  bool _physicalMoveInProgress = false;
  String? _pendingPhysicalMaiaMove;
  // Runtime evidence of a completed write, not proof of physical completion.
  // Never restored: reconnect/restart must not re-enable or replay a command.
  String? _motorMoveDelivered;
  Object? _motorConfirmationAttempt;
  String? _lastChessnutIllegalPosition;
  bool _processingChessnutPosition = false;
  Map<String, String>? _queuedChessnutPosition;
  Timer? _chessnutLedRefreshTimer;
  int _chessnutLedRefreshGeneration = 0;
  int? _chessnutLedRefreshInFlightGeneration;

  final bool _hasStartingBoardLease;
  final bool returnToPrevious;
  GamePresentation? presentation;
  bool get _gameCanRun => presentation?.canRun() ?? false;
  bool get _feedbackForeground => presentation?.foreground() ?? false;
  bool get _feedbackRouteVisible => presentation?.routeVisible() ?? false;
  bool get _boardDialogOpen => presentation?.boardDialogOpen() ?? false;
  void _updateBoardUi(VoidCallback action) {
    action();
    _changed();
  }

  bool _startingGame = false;
  bool _storageBlocked = false;
  bool _storageFailed = false;
  bool _reviewOpen = false;
  bool _settingsOpen = false;
  bool _claimDialogOpen = false;
  bool _claimPromptSuppressed = false;
  bool _clearingGameSession = false;
  bool _resumeStartedGameWhenVisible = false;
  bool _leavingGame = false;
  bool _boardFlipped = false;
  bool _premovesEnabled = true;
  bool _premovePenalty = false;
  bool _multiplePremoves = false;
  final PremoveSequence _premoves = PremoveSequence();

  final Random _timingRandom;
  final Future<Float32List> Function(List<String>, int)? maiaEvaluator;
  final EndgameDrillController? drill;
  int elo = defaultMaiaPlayElo;
  bool humanTiming = defaultHumanMoveTiming;
  TimePreset timePreset = TimePreset.unlimited;
  int customMinutes = 10, customIncrement = 0;
  bool drawOfferEvaluating = false;
  Object? drawOfferRequest;
  String? lastDrawOfferFen;
  bool savedAsIncomplete = false, importedPgn = false;
  String? drillAttemptId;
  bool get clockEnabled =>
      drill == null ? timePreset != TimePreset.unlimited : drill!.config!.seconds != 0;
  int get baseMinutes => timePreset == TimePreset.custom ? customMinutes : timePreset.minutes;
  int get incrementSeconds =>
      drill?.config?.increment ??
      (timePreset == TimePreset.custom ? customIncrement : timePreset.increment);
  bool get clocksActivated => drill?.clockActivated ?? true;
  int? get maiaTimingSeconds => !clockEnabled
      ? null
      : drill == null
      ? baseMinutes * 60
      : drill!.maiaInitialMillis ~/ 1000;
  bool get playerIsWhite => _playerColor == dc.Side.white;

  final Stopwatch Function() _clockFactory;
  late final LocalGameClock clock;
  bool useMoveHistory = false;
  List<String> historyPrefix = const [];
  MaiaPlaySettings sampling = const MaiaPlaySettings();
  String samplingGameId = SamplingCapture.newId();
  DateTime? samplingStartedAt;
  final MaiaInferenceScope inferenceScope = MaiaInferenceScope();
  NativeTree _tree = NativeTree(
    nt.Root(position: dc.Chess.initial),
    {'Result': '*'},
    [],
    UciPath.empty,
  );
  int _generation = 0;
  bool _disposed = false;
  bool _started = false;
  bool _thinking = false;
  bool _maiaFailed = false;
  String? _result;
  _GameEnding? _ending;
  dc.Side _playerColor = dc.Side.white;
  _PlayMessage _status = _PlayMessage.chooseSettings;

  NativeTree get tree => _tree;
  int get generation => _generation;
  bool get started => _started;
  dc.Side get playerColor => _playerColor;
  bool get thinking => _thinking;
  bool get maiaFailed => _maiaFailed;
  String get statusCode => _status.name;
  bool get finished => _result != null;
  String? get result => _result;
  String? get forcedResult => _ending == _GameEnding.natural ? null : _result;
  bool get naturalGameOver => _ending == _GameEnding.natural;
  int get ply => _tree.playedPath.size;
  dc.Position get position => _tree.root.nodeAt(_tree.playedPath).position;
  bool get isPlayerTurn => position.turn == _playerColor;
  bool get drawClaimAvailable => _started && !finished && canClaimDraw(position, positions);

  Iterable<nt.Branch> get playedMoves => _tree.root.branchesOn(_tree.playedPath);
  Iterable<String> get sanMoves => playedMoves.map((node) => node.sanMove.san);
  Iterable<dc.Position> get positions =>
      _tree.root.nodesOn(_tree.playedPath).map((node) => node.position);
  Iterable<String> get positionFens => positions.map((p) => p.fen);
  Iterable<String> get uciMoves sync* {
    var before = _tree.root.position;
    for (final node in playedMoves) {
      yield standardUci(before, node.sanMove.move);
      before = node.position;
    }
  }

  dc.Position positionAt(int ply) => _tree.root.nodeAt(_tree.playedPath.truncate(ply)).position;

  ClockSnapshot? clockAt(int ply) {
    final reading = _tree.root.nodeAt(_tree.playedPath.truncate(ply)).localClockCheckpoint?.reading;
    return reading == null ? null : ClockSnapshot(reading.whiteMillis, reading.blackMillis);
  }

  /// The existing wire format is derived only at the repository boundary.
  List<Object?> get savedClockHistory => [
    for (final node in _tree.root.nodesOn(_tree.playedPath))
      if (node.localClockCheckpoint?.reading case final reading?)
        [reading.whiteMillis, reading.blackMillis]
      else
        null,
  ];

  void _restoreClockCheckpoints(Object? saved) {
    final entries = saved is List ? saved : const [];
    var ply = 0;
    for (final node in _tree.root.nodesOn(_tree.playedPath)) {
      final entry = ply < entries.length ? entries[ply] : null;
      node.localClockCheckpoint = (
        reading:
            entry is List &&
                entry.length == 2 &&
                entry[0] is int &&
                entry[1] is int &&
                entry[0] >= 0 &&
                entry[1] >= 0
            ? (whiteMillis: entry[0] as int, blackMillis: entry[1] as int)
            : null,
      );
      ply++;
    }
  }

  void _recordClock() {
    final reading = clock.committedSnapshot;
    _tree.root.nodeAt(_tree.playedPath).localClockCheckpoint = (
      reading: (whiteMillis: reading.whiteMillis, blackMillis: reading.blackMillis),
    );
  }

  void startNewGame({
    required dc.Position initialPosition,
    required Map<String, String> headers,
    required dc.Side playerSide,
    required int whiteMillis,
    required int blackMillis,
    required int incrementMillis,
    required bool timed,
    bool activated = true,
  }) {
    _invalidate();
    _tree = NativeTree(nt.Root(position: initialPosition), Map.of(headers), [], UciPath.empty);
    _playerColor = playerSide;
    _started = true;
    _maiaFailed = false;
    _result = null;
    _ending = null;
    clock.setupClock(
      whiteMillis: whiteMillis,
      blackMillis: blackMillis,
      incrementMillis: incrementMillis,
      enabled: timed,
      turn: initialPosition.turn,
      activated: activated,
    );
    _recordClock();
    _status = _finishNaturalGame() ?? _PlayMessage.gameInProgress;
    _changed();
  }

  void loadGame({
    required NativeTree tree,
    required Object? clockHistory,
    required dc.Side playerSide,
    required int whiteMillis,
    required int blackMillis,
    required int incrementMillis,
    required bool timed,
    required bool paused,
    required bool activated,
    required Object? savedStatus,
    String? recordedResult,
    String? forcedResult,
    bool maiaFailed = false,
  }) {
    _invalidate();
    _tree = tree;
    _restoreClockCheckpoints(clockHistory);
    _playerColor = playerSide;
    _started = true;
    _maiaFailed = maiaFailed;
    _result = null;
    _ending = null;
    final terminal =
        recordedResult != null ||
        forcedResult != null ||
        naturalGameResult(position, positions: positions) != null;
    clock.setupClock(
      whiteMillis: whiteMillis,
      blackMillis: blackMillis,
      incrementMillis: incrementMillis,
      enabled: timed,
      turn: position.turn,
      paused: paused || maiaFailed || terminal,
      activated: activated,
    );
    if (recordedResult != null) {
      _setEnding(recordedResult, _GameEnding.recorded);
      _status = _PlayMessage.restore(savedStatus);
    } else if (_finishNaturalGame() case final ending?) {
      _status = ending;
    } else if (forcedResult != null) {
      _setEnding(forcedResult, _GameEnding.recorded);
      _status = _PlayMessage.restore(savedStatus);
    } else {
      _status = _PlayMessage.restore(savedStatus);
    }
    _changed();
  }

  /// Truncate only the played endpoint. Native children retain editable notes.
  void takeback(int plies) {
    if (!_started || finished || plies <= 0 || plies > ply) return;
    final fallback = ClockSnapshot(
      clock.liveMillis(dc.Side.white),
      clock.liveMillis(dc.Side.black),
    );
    _invalidate();
    final target = max(0, ply - plies);
    final branches = playedMoves.toList();
    for (final branch in branches.skip(target)) {
      branch.localClockCheckpoint = null;
      final note = <String, dynamic>{
        if (branch.comments != null)
          'comments': branch.comments!.map((c) => c.makeComment()).toList(),
        if (branch.startingComments != null)
          'startingComments': branch.startingComments!.map((c) => c.makeComment()).toList(),
        if (branch.nags != null) 'nags': branch.nags,
      };
      applyNativeNote(branch, PgnClockExporter.withoutClockTags(note));
    }
    _tree.playedPath = _tree.playedPath.truncate(target);
    final restored = clockAt(target) ?? fallback;
    clock.setupClock(
      whiteMillis: restored.whiteMillis,
      blackMillis: restored.blackMillis,
      incrementMillis: clock.incrementMillis,
      enabled: clock.enabled,
      turn: position.turn,
      paused: false,
      activated: clock.activated,
    );
    _result = null;
    _ending = null;
    _maiaFailed = false;
    _tree.headers['Result'] = '*';
    _tree.headers.remove('Termination');
    _status = _PlayMessage.moveTakenBack;
    _changed();
  }

  Future<String?> playEngineMove({
    required Random timingRandom,
    required Future<void> Function(Duration) responseDelay,
    Future<Float32List> Function(List<String>, int)? evaluator,
  }) async {
    if (_disposed || !_started || finished || isPlayerTurn || clock.paused || _thinking) {
      return null;
    }
    final generation = _generation;
    CapturedDecision? capture;
    final thinkingTimer = _clockFactory()..start();
    _thinking = true;
    _maiaFailed = false;
    _changed();
    try {
      final modelPositions = List<String>.unmodifiable([...historyPrefix, ...positionFens]);
      final tokens = MaiaEncoding.historicalTokens(modelPositions, useMoveHistory: useMoveHistory);
      capture = SamplingCapture.instance.begin(
        gameId: samplingGameId,
        game: SamplingCapture.instance.enabled ? samplingGameSummary() : null,
        generation: generation,
        ply: ply,
        fen: position.fen,
        positions: modelPositions,
        prefix: historyPrefix,
        history: useMoveHistory,
        elo: elo,
        tokens: tokens,
        backend: evaluator == null ? 'onnx-android' : 'injected-evaluator',
      );
      final response = evaluator != null
          ? await evaluator(modelPositions, elo)
          : await MaiaInferenceQueue.predict(
              {'tokens': tokens, 'selfElo': elo, 'opponentElo': elo},
              replaceableScope: inferenceScope,
              capture: capture,
            );
      if (evaluator != null) capture?.output(response);
      if (_disposed || generation != _generation || finished) return null;
      if (response == null || response.length != 4352 || response.any((v) => !v.isFinite)) {
        capture?.finish('invalid-output');
        throw StateError('Maia returned an invalid policy vector.');
      }
      final logits = response.toList(growable: false);
      final legalMoves = standardLegalMoves(position);
      final effectiveSampling = sampling.forFen(position.fen);
      final move = MaiaEncoding.sampleLegalMove(
        position,
        legalMoves,
        logits,
        temperature: effectiveSampling.temperature,
        topP: effectiveSampling.topP,
        onSample: capture == null
            ? null
            : (trace) => capture!.sampling({
                ...trace,
                'configuredTemperature': sampling.temperature,
                'configuredTopP': sampling.topP,
                'maxOpeningVariety': sampling.maxOpeningVariety,
                'openingVarietyApplied': effectiveSampling.opening,
                'fullMoveNumber': effectiveSampling.moveNumber,
              }),
      );
      if (humanTiming) {
        final target = sampleHumanMoveTime(
          timingRandom,
          baseSeconds: maiaTimingSeconds,
          incrementSeconds: clock.incrementMillis ~/ 1000,
        );
        final remaining = target - thinkingTimer.elapsed;
        if (remaining > Duration.zero) {
          await responseDelay(remaining);
        }
      }
      if (_disposed || generation != _generation || finished) return null;
      final maiaUci = standardUci(position, move);
      if (!_applyMove(move)) {
        capture?.finish('clock-expired');
        return null;
      }

      capture?.finish('committed', committedFen: position.fen, move: maiaUci);
      return maiaUci;
    } catch (error, stackTrace) {
      capture?.finish(
        error is TimeoutException ? 'timeout' : 'error',
        error: error.runtimeType.toString(),
      );
      if (_disposed || generation != _generation) return null;
      unawaited(AppDiagnostics.record('maia-game', error, stackTrace));
      _maiaFailed = true;
      _status = _PlayMessage.maiaErrorPleaseRetry;
      pause();
      _changed();
      if (presentation != null) unawaited(saveGame(flipped: _boardFlipped));
      return null;
    } finally {
      capture?.finish('cancelled-or-stale');
    }
  }

  Map<String, Object?> snapshot({
    String? recentState,
    required bool flipped,
    Map<String, Object?> board = const {},
  }) => {
    'schema': 2,
    'type': 'game',
    'recentState':
        recentState ??
        (finished
            ? 'completed'
            : savedAsIncomplete
            ? 'incomplete'
            : 'active'),
    'pgn': exportPgn(),
    if (importedPgn) ...{
      'importedPgn': true,
      'importedWhite': tree.headers['White'],
      'importedBlack': tree.headers['Black'],
    },
    'positions': positionFens.toList(),
    'uciMoves': uciMoves.toList(),
    'tree': annotatedTree().toJson(),
    'playerIsWhite': playerIsWhite,
    'elo': elo,
    'samplingGameId': samplingGameId,
    'samplingStartedAt': samplingStartedAt?.toUtc().toIso8601String(),
    'maiaUseMoveHistory': useMoveHistory,
    'maiaSampling': sampling.toJson(),
    'historyPrefix': historyPrefix,
    'timePreset': timePreset.name,
    'customMinutes': customMinutes,
    'customIncrement': customIncrement,
    'whiteMillis': clock.liveMillis(dc.Side.white),
    'blackMillis': clock.liveMillis(dc.Side.black),
    'clockHistory': savedClockHistory,
    // UTC keeps elapsed-clock recovery stable if Android's timezone changes
    // while the process is stopped. Legacy local timestamps still parse.
    'savedAt': DateTime.now().toUtc().toIso8601String(),
    'forcedResult': forcedResult,
    if (lastDrawOfferFen != null) 'lastDrawOfferFen': lastDrawOfferFen,
    'status': _status.legacy,
    'statusCode': _status.name,
    'clockPaused': clock.paused,
    'maiaFailed': _maiaFailed,
    'flipped': flipped,
    if (_chessnutGameActive)
      'electronicBoard': _boardKind == BoardKind.chessnut ? 'chessnut-go' : _boardKind.name,
    if (_chessnutGameActive && _selectedBoardId != null) 'electronicBoardId': _selectedBoardId,
    if (_pendingPhysicalMaiaMove != null) 'pendingPhysicalMaiaMove': _pendingPhysicalMaiaMove,
    if (_chessnutTakebackRestoreActive) 'chessnutTakebackRestore': true,
    if (_chessnutResetPending) 'chessnutResetPending': true,
    ...board,
  };

  Future<bool> saveGame({
    required bool flipped,
    bool allowDuringStart = false,
    Map<String, Object?> board = const {},
  }) async {
    if (!_started || _reviewOpen || _clearingGameSession || (_startingGame && !allowDuringStart)) {
      return true;
    }
    updateSamplingGame();
    final saved = snapshot(flipped: flipped, board: board);
    if (drill == null) {
      await ActiveSessionStore.save(saved);
      return true;
    }
    final owner = drillAttemptId;
    if (owner == null || owner != drill!.attemptId) return true;
    return drill!.persistGame({
      ...saved,
      'result': result,
      'termination': tree.headers['Termination'],
    }, owner);
  }

  void updateSamplingGame() {
    final capture = SamplingCapture.instance;
    if (capture.enabled || capture.hasStorage) {
      capture.updateGame(samplingGameId, samplingGameSummary());
    }
  }

  Map<String, Object?> samplingGameSummary() {
    final seconds = drill?.config?.seconds ?? baseMinutes * 60;
    final minutes = seconds % 60 == 0 ? seconds ~/ 60 : seconds / 60;
    return {
      'playerIsWhite': playerIsWhite,
      'elo': elo,
      'result': result ?? '*',
      'opening': OpeningNames.identifyPositions(positionFens.toList()),
      'timeControl': clockEnabled ? '$minutes+$incrementSeconds' : '-',
      if (drill != null) 'maiaInitialSeconds': drill!.maiaInitialMillis ~/ 1000,
      'startedAt': samplingStartedAt?.toUtc().toIso8601String(),
    };
  }

  NativeTree annotatedTree() => annotateClocks(
    baseSeconds: !clockEnabled ? null : drill?.config?.seconds ?? baseMinutes * 60,
    incrementSeconds: incrementSeconds,
  );

  String exportPgn() {
    if (drill != null) _setDrillPgnHeaders();
    return annotatedTree().exportPlayed();
  }

  void _setDrillPgnHeaders() {
    final cfg = drill!.config!;
    final maia = drill!.maiaInitialMillis ~/ 1000;
    final white = playerIsWhite ? cfg.seconds : maia;
    final black = playerIsWhite ? maia : cfg.seconds;
    tree.headers.addAll({
      'TimeControl': !clockEnabled
          ? '-'
          : white == black
          ? '$white+${cfg.increment}'
          : '?',
      'WhiteTimeControl': !clockEnabled ? '-' : '$white+${cfg.increment}',
      'BlackTimeControl': !clockEnabled ? '-' : '$black+${cfg.increment}',
      'XMobileMaiaDrill': cfg.kind.name,
      'XMobileMaiaDrillVariant': cfg.variant,
      'XMobileMaiaDrillMaiaTimeSeconds': '$maia',
    });
  }

  void clearGame() {
    _invalidate();
    clock.stop();
    _tree = NativeTree(nt.Root(position: dc.Chess.initial), {'Result': '*'}, [], UciPath.empty);
    _started = false;
    _result = null;
    _ending = null;
    _status = _PlayMessage.chooseSettings;
    _changed();
  }

  /// Review may delete/reorder contexts; only its exact surviving source anchor
  /// receives the actual game's suffix and local paired checkpoints.
  void acceptAnnotations(NativeTree edited, UciPath anchor) {
    final source = _tree;
    _tree = edited.copy()..restorePlayedLine(source, anchor);
    final before = source.root.nodesOn(source.playedPath).iterator;
    for (final node in _tree.root.nodesOn(_tree.playedPath)) {
      if (!before.moveNext()) break;
      node.localClockCheckpoint = before.current.localClockCheckpoint;
    }
  }

  NativeTree annotateClocks({required int? baseSeconds, required int incrementSeconds}) {
    PgnClockExporter.annotate(
      _tree,
      history: [for (var i = 0; i <= ply; i++) clockAt(i)],
      baseSeconds: baseSeconds,
      incrementSeconds: incrementSeconds,
    );
    return _tree;
  }

  void _invalidate() {
    _generation++;
    inferenceScope.invalidate();
    _thinking = false;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _setEnding(String result, _GameEnding ending, {String? termination}) {
    _result = result;
    _ending = ending;
    _tree.headers['Result'] = result;
    if (termination != null) _tree.headers['Termination'] = termination;
    clock.stop();
    _thinking = false;
  }

  _PlayMessage get _resultText {
    if (_ending == _GameEnding.natural) {
      if (position.isCheckmate) {
        return isPlayerTurn ? _PlayMessage.checkmateMaiaWins : _PlayMessage.checkmateYouWin;
      }
      return _PlayMessage.drawResult;
    }
    if (_result == '1/2-1/2') {
      return _tree.headers['Termination'] == 'Time forfeit'
          ? _PlayMessage.timeoutInsufficientMaterial
          : _tree.headers['Termination'] == 'Draw by agreement'
          ? _PlayMessage.drawByAgreement
          : _PlayMessage.drawResult;
    }
    if (_result != null) {
      final playerWon = (_result == '1-0') == (_playerColor == dc.Side.white);
      return playerWon ? _PlayMessage.youWin : _PlayMessage.maiaWins;
    }
    return _PlayMessage.gameEnded;
  }

  _PlayMessage? _finishNaturalGame() {
    final result = naturalGameResult(position, positions: positions);
    if (result == null) return null;
    _setEnding(result, _GameEnding.natural);
    return _resultText;
  }

  bool makeMove(dc.Move move, {bool penalizedPremove = false}) {
    if (!_started || _thinking || finished || clock.paused) return false;
    return _applyMove(move, penalizedPremove: penalizedPremove);
  }

  /// Clock handoff must succeed before the native tree gains a played move.
  bool _applyMove(dc.Move move, {bool penalizedPremove = false}) {
    if (finished || !position.isLegal(move)) return false;
    if (!clock.switchSide(
      newSideToMove: position.turn.opposite,
      premoveChargeMillis: penalizedPremove ? 100 : null,
    )) {
      return false;
    }
    if (drill != null) drill!.clockActivated = true;
    final (path, _) = _tree.root.addMoveAt(_tree.playedPath, move);
    _tree.playedPath = path!;
    _tree.root.promoteAt(path, toMainline: true);
    _recordClock();
    _status = _finishNaturalGame() ?? _PlayMessage.gameInProgress;
    _changed();
    return true;
  }

  bool claimDraw() {
    if (!drawClaimAvailable) return false;
    clock.pause();
    _invalidate();
    _setEnding(
      '1/2-1/2',
      _GameEnding.claimed,
      termination: position.halfmoves >= 100 ? '50-move rule' : 'Threefold repetition',
    );
    _status = _PlayMessage.drawResult;
    _changed();
    return true;
  }

  bool resign() {
    if (!_started || finished || _thinking) return false;
    clock.checkFlag();
    if (finished) return false;
    clock.pause();
    _invalidate();
    _setEnding(
      _playerColor == dc.Side.white ? '0-1' : '1-0',
      _GameEnding.resigned,
      termination: 'Player resigned',
    );
    _status = _PlayMessage.youResigned;
    _changed();
    return true;
  }

  bool agreeDraw() {
    if (!_started || finished) return false;
    clock.checkFlag();
    if (finished) return false;
    clock.pause();
    _invalidate();
    _setEnding('1/2-1/2', _GameEnding.agreed, termination: 'Draw by agreement');
    _status = _PlayMessage.drawByAgreement;
    _changed();
    return true;
  }

  void _onFlag(dc.Side side) {
    if (!_started || finished) return;
    _invalidate();
    final result = timeoutGameResult(position);
    _setEnding(result, _GameEnding.timeout, termination: 'Time forfeit');
    _status = result == '1/2-1/2'
        ? _PlayMessage.timeoutInsufficientMaterial
        : side == dc.Side.white
        ? _PlayMessage.whiteOutOfTime
        : _PlayMessage.blackOutOfTime;
    _changed();
    if (presentation != null) {
      presentation!.syncBoard(animate: false, resetPremove: true);
      unawaited(saveGame(flipped: _boardFlipped));
      presentation!.conclusion();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopChessnutLedRefresh();
    unawaited(_chessnutSubscription?.cancel());
    _boardLease.onSuspended = null;
    unawaited(
      _boardLease.release(disconnect: _hasStartingBoardLease, restorePrevious: returnToPrevious),
    );
    presentation = null;
    _invalidate();
    clock.dispose();
    super.dispose();
  }
}
