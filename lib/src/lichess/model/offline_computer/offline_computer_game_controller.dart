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
  GameController({Stopwatch Function()? clockFactory}) {
    clock = LocalGameClock(clockFactory: clockFactory, onFlag: _onFlag);
  }

  late final LocalGameClock clock;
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
  bool get drawClaimAvailable =>
      _started && !finished && canClaimDraw(position, positions.toList());

  Iterable<nt.Branch> get playedMoves =>
      _tree.root.branchesOn(_tree.playedPath);
  Iterable<String> get sanMoves => playedMoves.map((node) => node.sanMove.san);
  Iterable<String> get positions =>
      _tree.root.nodesOn(_tree.playedPath).map((node) => node.position.fen);
  Iterable<String> get uciMoves sync* {
    var before = _tree.root.position;
    for (final node in playedMoves) {
      yield standardUci(before, node.sanMove.move);
      before = node.position;
    }
  }

  dc.Position positionAt(int ply) =>
      _tree.root.nodeAt(_tree.playedPath.truncate(ply)).position;

  ClockSnapshot? clockAt(int ply) {
    final reading = _tree.root
        .nodeAt(_tree.playedPath.truncate(ply))
        .localClockCheckpoint
        ?.reading;
    return reading == null
        ? null
        : ClockSnapshot(reading.whiteMillis, reading.blackMillis);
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
      reading: (
        whiteMillis: reading.whiteMillis,
        blackMillis: reading.blackMillis,
      ),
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
    _tree = NativeTree(
      nt.Root(position: initialPosition),
      Map.of(headers),
      [],
      UciPath.empty,
    );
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
        naturalGameResult(position, positions: positions.toList()) != null;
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

  void pause() {
    if (!_started || clock.paused || finished) return;
    clock.pause();
    _invalidate();
    _changed();
  }

  void resume({required bool activated}) {
    if (!_started || finished || _maiaFailed || !clock.paused) return;
    clock.resume(position.turn, activated: activated);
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
          'startingComments': branch.startingComments!
              .map((c) => c.makeComment())
              .toList(),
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
        return isPlayerTurn
            ? _PlayMessage.checkmateMaiaWins
            : _PlayMessage.checkmateYouWin;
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
    final result = naturalGameResult(position, positions: positions.toList());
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
      termination: position.halfmoves >= 100
          ? '50-move rule'
          : 'Threefold repetition',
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
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidate();
    clock.dispose();
    super.dispose();
  }
}
