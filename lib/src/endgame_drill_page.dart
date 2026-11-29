part of '../main.dart';

extension EndgameLabels on EndgameKind {
  String label(AppLocalizations s) => switch (this) {
    EndgameKind.pawnWin => s.drillPawnWin,
    EndgameKind.pawnDraw => s.drillPawnDraw,
    EndgameKind.queen => s.drillQueen,
    EndgameKind.twoQueens => s.drillTwoQueens,
    EndgameKind.queenRook => s.drillQueenRook,
    EndgameKind.twoRooks => s.drillTwoRooks,
    EndgameKind.rook => s.drillRook,
    EndgameKind.bishops => s.drillBishops,
    EndgameKind.bishopKnight => s.drillBishopKnight,
    EndgameKind.twoPawns => s.drillTwoPawns,
    EndgameKind.rookPawn => s.drillRookPawn,
    EndgameKind.rookThreePawns => s.drillRookThreePawns,
    EndgameKind.lucena => s.drillLucena,
    EndgameKind.philidor => s.drillPhilidor,
  };
  String goal(AppLocalizations s) => defending
      ? s.drillDrawGoal
      : optionalPawns
      ? s.drillCheckmateGoal
      : s.drillWinGoal;
}

class EndgameDrillsPage extends StatefulWidget {
  const EndgameDrillsPage({this.controller, super.key});
  final EndgameDrillController? controller;
  @override
  State<EndgameDrillsPage> createState() => _EndgameDrillsPageState();
}

class _EndgameDrillsPageState extends State<EndgameDrillsPage>
    with WidgetsBindingObserver {
  late final EndgameDrillController c =
      widget.controller ?? EndgameDrillController();
  late final cg.ChessboardController board;
  final PremoveSequence _premoves = PremoveSequence();
  final _seconds = TextEditingController(text: '90'),
      _increment = TextEditingController(text: '0');
  EndgameKind _kind = EndgameKind.pawnWin;
  bool _noPawns = false, _setup = true, _loading = true, _spinner = false;
  bool _changingPremove = false,
      _premoveScheduled = false,
      _multiple = false,
      _premovesEnabled = true;
  bool _sounds = false,
      _haptics = true,
      _includeAnalysis = true,
      _leaving = false;
  bool _setupError = false;
  int _elo = 1600;
  String _time = '30';
  final Map<String, Map<String, dynamic>> _times = {};
  String? _seenAttempt, _shownResult;
  String? _boardSignature, _feedbackFen;
  int _feedbackMoves = 0;
  Timer? _ticker, _preparing;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    board = cg.ChessboardController(game: _boardData());
    board.premoveNotifier.addListener(_onPremove);
    c.addListener(_changed);
    _ticker = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => c.tick(),
    );
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      c.humanTiming = _readValidatedPreference<bool>(
        prefs,
        'humanTiming',
        fallback: defaultHumanMoveTiming,
        decode: (value) => value is bool ? value : null,
      );
      _elo = _readMaiaRatingPreference(
        prefs,
        maiaPlayEloPreferenceKey,
        fallback: defaultMaiaPlayElo,
      );
      final raw = prefs.getString('endgameDrillSettingsV1');
      if (raw != null) {
        try {
          final data = jsonDecode(raw) as Map;
          _kind = EndgameKind.values.byName(data['kind'] as String);
          _noPawns = data['noPawns'] == true;
          _elo = _decodeMaiaRating(data['elo']) ?? _elo;
          final times = data['times'];
          if (times is Map) {
            for (final kind in EndgameKind.values) {
              final entry = times[kind.name];
              if (entry is Map) {
                _times[kind.name] = Map<String, dynamic>.from(entry);
              }
            }
          }
        } catch (error, stack) {
          await AppDiagnostics.record('endgame-preferences', error, stack);
        }
      }
      _chooseTime();
      _multiple = prefs.getBool('multiplePremoves') == true;
      _premovesEnabled = prefs.getBool('premovesEnabled') ?? true;
      _sounds = prefs.getBool(gameSoundsPreferenceKey) ?? false;
      _haptics = prefs.getBool(gameHapticsPreferenceKey) ?? true;
      c.useMoveHistory = prefs.getBool('maiaUseMoveHistoryV1') ?? false;
      c.sampling = MaiaPlaySettings.restore(
        null,
        fallbackTemperature:
            (prefs.getDouble('temperatureV2') ?? defaultMaiaTemperature),
        fallbackTopP: (prefs.getDouble('topPV2') ?? defaultMaiaTopP),
      );
      await c.restore();
      if (c.hasAttempt && c.finished) {
        _setup = false;
        _shownResult = c.attemptId;
      }
    } catch (error, stack) {
      await AppDiagnostics.record('endgame-load', error, stack);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _chooseTime() {
    final value = _times[_kind.name];
    final preset = value?['preset'];
    _time = ['15', '30', '60', '120', '300', '0', 'custom'].contains(preset)
        ? preset as String
        : '${_kind.defaultSeconds}';
    final sec = value?['seconds'], inc = value?['increment'];
    _seconds.text = sec is int && sec >= 1 && sec <= 3600 ? '$sec' : '90';
    _increment.text = inc is int && inc >= 0 && inc <= 30 ? '$inc' : '0';
  }

  bool get _validTime =>
      _time != 'custom' ||
      ((int.tryParse(_seconds.text) ?? 0) >= 1 &&
          (int.tryParse(_seconds.text) ?? 0) <= 3600 &&
          (int.tryParse(_increment.text) ?? -1) >= 0 &&
          (int.tryParse(_increment.text) ?? 31) <= 30);
  DrillConfig get _selection => DrillConfig(
    kind: _kind,
    noPawns: _noPawns,
    elo: _elo,
    seconds: _time == 'custom' ? int.parse(_seconds.text) : int.parse(_time),
    increment: _time == 'custom' ? int.parse(_increment.text) : 0,
  );
  Future<void> _preferences() async {
    _times[_kind.name] = {
      'preset': _time,
      'seconds': int.tryParse(_seconds.text) ?? 90,
      'increment': int.tryParse(_increment.text) ?? 0,
    };
    if (!await (await SharedPreferences.getInstance()).setString(
      'endgameDrillSettingsV1',
      jsonEncode({
        'kind': _kind.name,
        'elo': _elo,
        'noPawns': _noPawns,
        'times': _times,
      }),
    )) {
      throw const FileSystemException('Drill preferences unavailable');
    }
  }

  void _rememberTime() {
    if (_validTime) {
      _times[_kind.name] = {
        'preset': _time,
        'seconds': int.tryParse(_seconds.text) ?? 90,
        'increment': int.tryParse(_increment.text) ?? 0,
      };
    }
  }

  Future<void> _new({bool retry = false, bool fromSetup = false}) async {
    if (c.busy || _loading || (fromSetup && !_validTime)) return;
    _preparing?.cancel();
    _spinner = false;
    _preparing = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _spinner = true);
    });
    try {
      if (fromSetup) await _preferences();
      if (!mounted) return;
      _setupError = false;
      final ok = await c.newPosition(
        fromSetup ? _selection : c.config ?? _selection,
        retry: retry,
      );
      if (mounted && ok) setState(() => _setup = false);
    } catch (error, stack) {
      _setupError = true;
      await AppDiagnostics.record('endgame-preferences-save', error, stack);
    } finally {
      _preparing?.cancel();
      if (mounted) setState(() => _spinner = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      c.cancelPreparation();
      unawaited(c.pause());
    }
  }

  void _feedback(GameFeedbackEvent event) => unawaited(
    GameFeedbackService.instance.play(
      event,
      soundsEnabled: _sounds,
      hapticsEnabled: _haptics,
      isCurrent: () => mounted && (!c.paused || c.finished),
    ),
  );
  void _changed() {
    if (!mounted) return;
    final changedAttempt = c.attemptId != _seenAttempt;
    if (!changedAttempt &&
        _feedbackFen != null &&
        c.moves.length == _feedbackMoves + 1) {
      final previous = chess.Chess.fromFEN(_feedbackFen!);
      final accepted = previous
          .generate_moves()
          .where((m) => MaiaEncoding.uci(m) == c.moves.last)
          .firstOrNull;
      if (accepted != null) {
        previous.move(accepted);
        _feedback(
          acceptedMoveFeedbackEvent(
            capture: accepted.captured != null,
            check: previous.in_check,
          ),
        );
        if (c.finished) _feedback(GameFeedbackEvent.gameEnd);
      }
    }
    _feedbackMoves = c.moves.length;
    _feedbackFen = c.hasAttempt ? c.fen : null;
    if (c.attemptId != _seenAttempt || c.paused || c.finished) {
      _premoves.clear();
      _changingPremove = true;
      board.premove = null;
      _changingPremove = false;
      _seenAttempt = c.attemptId;
    }
    final signature =
        '${c.fen}/${c.paused}/${c.busy}/${c.hasAttempt ? c.playerWhite : true}/${_premoves.moves.map((m) => m.uci).join(',')}';
    if (signature != _boardSignature) {
      board.updatePosition(_boardData(), animate: true);
      _boardSignature = signature;
    }
    setState(() {});
    if (c.canMove && !_premoves.isEmpty && !_premoveScheduled) {
      _premoveScheduled = true;
      scheduleMicrotask(() async {
        _premoveScheduled = false;
        if (!mounted || !c.canMove) return;
        final move = _premoves.takeNext();
        if (move != null && !await c.play(move.uci)) _premoves.clear();
      });
    }
    if (!_setup && c.finished && _shownResult != c.attemptId) {
      _shownResult = c.attemptId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_resultDialog());
      });
    }
  }

  cg.GameData _boardData() {
    final fen = c.hasAttempt ? c.fen : chess.Chess.DEFAULT_POSITION;
    final pos = dc.Chess.fromSetup(dc.Setup.parseFen(fen));
    final side = c.hasAttempt && c.playerWhite ? dc.Side.white : dc.Side.black;
    return cg.GameData(
      fen: _premoves.isEmpty ? fen : _premoves.project(fen, side),
      playerSide: !c.hasAttempt || c.paused || c.finished || c.busy
          ? cg.PlayerSide.none
          : c.playerWhite
          ? cg.PlayerSide.white
          : cg.PlayerSide.black,
      sideToMove: pos.turn,
      validMoves: dc.makeLegalMoves(pos),
      kingSquareInCheck: pos.isCheck ? pos.board.kingOf(pos.turn) : null,
      lastMove: c.moves.isEmpty ? null : dc.NormalMove.fromUci(c.moves.last),
    );
  }

  void _onPremove() {
    if (_changingPremove || !c.hasAttempt) return;
    final move = board.premove;
    if (move is! dc.NormalMove) return;
    if (!c.paused && !c.finished && !c.playerTurn && _premovesEnabled) {
      if (!_multiple) _premoves.clear();
      if (!_premoves.add(
        c.fen,
        c.playerWhite ? dc.Side.white : dc.Side.black,
        move,
      )) {
        _feedback(GameFeedbackEvent.invalid);
      }
    }
    _changingPremove = true;
    board.premove = null;
    _changingPremove = false;
    scheduleMicrotask(() {
      if (mounted) _changed();
    });
  }

  Future<void> _move(dc.Move move, {bool? viaDragAndDrop}) async {
    if (!await c.play(move.uci)) _feedback(GameFeedbackEvent.invalid);
  }

  Future<void> _back() async {
    if (_leaving) return;
    _leaving = true;
    final wasSetup = _setup;
    if (c.busy) c.cancelPreparation();
    await c.pause();
    if (mounted) {
      if (wasSetup &&
          (!c.busy || c.preparationCancelled) &&
          (!c.hasAttempt || c.problem != DrillProblem.storage)) {
        Navigator.of(context).pop();
      } else {
        setState(() => _setup = true);
      }
    }
    _leaving = false;
  }

  Future<void> _analysis() async {
    await c.pause();
    if (!mounted || !c.hasAttempt || c.problem == DrillProblem.storage) return;
    final session = AnalysisSession.fromPgn(c.pgn);
    final attempt = c.attemptId;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReviewPage(
          positions: session.positions,
          uciMoves: session.uciMoves,
          sanMoves: session.sanMoves,
          playerIsWhite: c.playerWhite,
          pgn: c.pgn,
          maiaElo: c.config!.elo,
          useMoveHistory: c.useMoveHistory,
          initialVariations: c.variations,
          initialCurrentFen: session.positions.last,
          title: l10n(context).analysisBoard,
          returnToGame: true,
          onHome: () async {},
          onSessionChanged: (_, _, tree, pgn) async {
            if (c.attemptId == attempt) await c.saveAnalysis(tree, pgn);
          },
        ),
      ),
    );
    if (mounted) _changed();
  }

  String _outcome(AppLocalizations s) => c.result == '1/2-1/2'
      ? (c.success ? s.drillDrawHeld : s.drillDraw)
      : c.timedOut
      ? (c.success ? s.youWin : s.maiaWins)
      : c.success
      ? s.drillCheckmate
      : s.drillCheckmated;
  Future<void> _resultDialog() async {
    final s = l10n(context);
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_outcome(s)),
        content: c.timedOut
            ? Text(
                c.result == '1/2-1/2'
                    ? s.timeoutInsufficientMaterial
                    : c.fen.split(' ')[1] == 'w'
                    ? s.whiteOutOfTime
                    : s.blackOutOfTime,
              )
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'retry'),
            child: Text(s.retry),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'analysis'),
            child: Text(s.analysisBoard),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.close),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'new'),
            child: Text(s.drillNewPosition),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'new') await _new();
    if (action == 'retry') await _new(retry: true);
    if (action == 'analysis') await _analysis();
  }

  Future<void> _action(String action) async {
    if (action == 'new') await _new();
    if (action == 'retry') await _new(retry: true);
    if (action == 'analysis') await _analysis();
    if (action == 'undo') await c.takeBack();
    if (action == 'save' && await c.saveGame() && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n(context).drillSaved)));
    }
    if (action == 'share' || action == 'file') {
      await c.pause();
      if (mounted) {
        await PgnFiles.export(
          context,
          c.pgn,
          share: action == 'share',
          includeAnalysis: _includeAnalysis,
        );
      }
    }
    if (action == 'copy') {
      await c.pause();
      await Clipboard.setData(
        ClipboardData(
          text: _includeAnalysis
              ? c.pgn
              : await PgnFiles._withoutAnalysis(c.pgn),
        ),
      );
    }
    if (action == 'exit') await _back();
    if (action == 'home') {
      await c.pause();
      if (mounted && c.problem != DrillProblem.storage) {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    }
  }

  Future<void> _retryStorage() async {
    if (!await c.retryStorage() || !mounted) return;
    if (_setup && c.hasAttempt && c.finished) {
      setState(() {
        _shownResult = c.attemptId;
        _setup = false;
      });
    }
  }

  Widget _problem() {
    final s = l10n(context);
    final text = switch (c.problem!) {
      DrillProblem.engine => s.maiaErrorPleaseRetry,
      DrillProblem.storage =>
        c.unsupportedCheckpoint
            ? s.savedGameVersionUnsupported
            : s.drillStorageError,
      DrillProblem.position => s.drillPositionUnavailable,
    };
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            text,
            semanticsLabel: text,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (c.problem == DrillProblem.storage)
            TextButton(
              key: const ValueKey('drill-storage-retry'),
              onPressed: c.busy ? null : _retryStorage,
              child: Text(s.retry),
            ),
        ],
      ),
    );
  }

  Widget _setupView() {
    final s = l10n(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<EndgameKind>(
                key: ValueKey(_kind),
                initialValue: _kind,
                isExpanded: true,
                decoration: InputDecoration(labelText: s.drill),
                items: [
                  for (final kind in EndgameKind.values)
                    DropdownMenuItem(
                      value: kind,
                      child: Text(kind.label(s), softWrap: true),
                    ),
                ],
                onChanged: c.busy
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _rememberTime();
                            _kind = value;
                            _chooseTime();
                          });
                        }
                      },
              ),
              if (_kind.optionalPawns)
                CheckboxListTile(
                  key: const ValueKey('drill-no-pawns'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _noPawns,
                  title: Text(s.drillNoPawns),
                  onChanged: c.busy
                      ? null
                      : (value) => setState(() => _noPawns = value!),
                ),
              const SizedBox(height: 12),
              Text(_kind.goal(s)),
              if (_kind.optionalPawns && !_noPawns)
                Text(
                  s.drillWithPawns,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 20),
              Text(s.playMaiaRating),
              Text('Maia $_elo'),
              Slider(
                value: _elo.toDouble(),
                min: 600,
                max: 2600,
                divisions: 20,
                label: 'Maia $_elo',
                onChanged: c.busy
                    ? null
                    : (v) => setState(() => _elo = v.round()),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('time-$_kind-$_time'),
                isExpanded: true,
                initialValue: _time,
                decoration: InputDecoration(labelText: s.timeControl),
                items: [
                  for (final value in [
                    '15',
                    '30',
                    '60',
                    '120',
                    '300',
                    '0',
                    'custom',
                  ])
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        value == '0'
                            ? s.unlimited
                            : value == 'custom'
                            ? s.custom
                            : '${int.parse(value) ~/ 60}:${(int.parse(value) % 60).toString().padLeft(2, '0')}',
                      ),
                    ),
                ],
                onChanged: c.busy ? null : (v) => setState(() => _time = v!),
              ),
              if (_time == 'custom') ...[
                const SizedBox(height: 16),
                TextField(
                  controller: _seconds,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: s.seconds),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _increment,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: '${s.increment} (${s.seconds})',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (!_validTime)
                  Text(
                    s.drillTimeInvalid,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
              const SizedBox(height: 20),
              Text(s.drillClockHelp),
              if (_time != '0') Text(s.drillMaiaTimeBonus),
              const SizedBox(height: 24),
              if (c.problem != null) _problem(),
              if (_setupError) Text(s.drillStorageError),
              if (c.hasAttempt && !c.finished)
                TextButton(
                  onPressed: c.busy
                      ? null
                      : () async {
                          await c.resume();
                          if (mounted && c.problem == null) {
                            setState(() => _setup = false);
                          }
                        },
                  child: Text(s.drillResume),
                ),
              FilledButton(
                key: const ValueKey('start-drill'),
                onPressed: c.busy || !_validTime
                    ? null
                    : () => _new(fromSetup: true),
                child: _spinner
                    ? const SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(),
                      )
                    : Text(s.drillStart),
              ),
              if (c.busy)
                TextButton(
                  onPressed: c.cancelPreparation,
                  child: Text(s.cancel),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playView(BoxConstraints box, {Widget? header}) {
    final s = l10n(context), cfg = c.config!;
    Widget player(bool human) => Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            human
                ? '${s.you} · ${c.playerWhite ? s.white : s.black}'
                : 'Maia ${cfg.elo}',
          ),
        ),
        const SizedBox(width: 8),
        Text(
          cfg.seconds == 0
              ? s.unlimited
              : _clockText(human ? c.remainingMillis : c.maiaRemainingMillis),
          key: ValueKey(human ? 'drill-clock' : 'drill-maia-clock'),
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    );
    Widget controls() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(cfg.kind.goal(s), style: Theme.of(context).textTheme.titleMedium),
        if (cfg.kind.optionalPawns && cfg.variant == 'pawns')
          Text(s.drillWithPawns),
        const SizedBox(height: 12),
        if (c.finished)
          Text(_outcome(s), style: Theme.of(context).textTheme.titleMedium)
        else if (c.thinking)
          Text(s.maiaIsThinking)
        else
          Text(
            c.paused
                ? s.drillPaused
                : c.waitingForFirstMove
                ? s.drillMoveToStart
                : c.playerTurn
                ? s.yourMove
                : s.maiaIsThinking,
          ),
        if (c.problem != null) _problem(),
        if (c.paused && !c.finished)
          FilledButton(
            onPressed: c.busy ? null : c.resume,
            child: Text(s.drillResume),
          ),
        if (!_premoves.isEmpty)
          Row(
            children: [
              Expanded(
                child: Text(
                  s.premovesList(_premoves.moves.map((m) => m.uci).join(' ')),
                ),
              ),
              IconButton(
                onPressed: () {
                  _premoves.clear();
                  _changed();
                },
                icon: const Icon(Icons.close),
                tooltip: s.cancelPremoves,
              ),
            ],
          ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: c.busy ? null : () => _new(retry: true),
              child: Text(s.retry),
            ),
            FilledButton(
              onPressed: c.busy ? null : () => _new(),
              child: Text(s.drillNewPosition),
            ),
          ],
        ),
      ],
    );
    final split = header != null;
    if (split) {
      final size = min(
        box.maxHeight - 16,
        box.maxWidth - _sidebarMinimum(context) - 32,
      ).clamp(120.0, double.infinity);
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            SizedBox.square(
              dimension: size,
              child: LayoutBuilder(
                builder: (_, b) => _sizedBoard(b.biggest.shortestSide),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(height: 56, child: header),
                      player(false),
                      const SizedBox(height: 20),
                      controls(),
                      const SizedBox(height: 20),
                      player(true),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final scale = MediaQuery.textScalerOf(context);
    final boardSize = min(
      box.maxWidth - 24,
      box.maxHeight -
          24 -
          28 -
          2 * max(24, scale.scale(14) * 1.5) -
          max(120, scale.scale(14) * 7),
    ).clamp(80.0, double.infinity);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          player(false),
          const SizedBox(height: 8),
          Center(child: _sizedBoard(boardSize)),
          const SizedBox(height: 8),
          player(true),
          const SizedBox(height: 12),
          Expanded(child: SingleChildScrollView(child: controls())),
        ],
      ),
    );
  }

  Widget _sizedBoard(double size) => SizedBox.square(
    dimension: size,
    child: cg.Chessboard(
      key: const ValueKey('drill-board'),
      size: size,
      orientation: c.playerWhite ? dc.Side.white : dc.Side.black,
      controller: board,
      onMove: _move,
      settings: boardPreferencesOf(context).interactiveSettings
          .copyWith(enablePremoves: _premovesEnabled),
    ),
  );
  String _clockText(int millis) {
    final seconds = (millis / 1000).ceil();
    return '${NumberFormat('0', l10n(context).localeName).format(seconds ~/ 60)}:${NumberFormat('00', l10n(context).localeName).format(seconds % 60)}';
  }

  @override
  Widget build(BuildContext context) {
    final s = l10n(context);
    final sidebar =
        !_setup &&
        _useBoardSidebar(context) &&
        MediaQuery.sizeOf(context).width >= 600;
    final appBar = AppBar(
      primary: !sidebar,
      leading: BackButton(
        onPressed: () async {
          if (_setup &&
              (!c.busy || c.preparationCancelled) &&
              (!c.hasAttempt || c.problem != DrillProblem.storage)) {
            Navigator.pop(context);
          } else {
            await _back();
          }
        },
      ),
      title: Text(_setup ? s.endgameDrills : c.config!.kind.label(s)),
      actions: [
        if (!_setup)
          PopupMenuButton<String>(
            key: const ValueKey('drill-menu'),
            enabled: !c.busy,
            onOpened: () => unawaited(c.pause()),
            onSelected: _action,
            itemBuilder: (_) => [
              PgnAnalysisExportOption<String>(
                initialValue: _includeAnalysis,
                onChanged: (v) => _includeAnalysis = v,
              ),
              for (final item in [
                ('new', s.drillNewPosition),
                ('retry', s.retry),
                ('analysis', s.analysisBoard),
                ('undo', s.takeBackMove),
                ('save', s.drillSaveGame),
                ('file', s.savePgnFile),
                ('share', s.sharePgn),
                ('copy', s.copyPgn),
                ('exit', s.back),
                ('home', s.home),
              ])
                PopupMenuItem(
                  value: item.$1,
                  enabled: !c.busy && (item.$1 != 'undo' || c.canTakeBack),
                  child: Text(item.$2),
                ),
            ],
          ),
      ],
    );
    return PopScope(
      canPop:
          _setup &&
          (!c.busy || c.preparationCancelled) &&
          (!c.hasAttempt || c.problem != DrillProblem.storage),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        appBar: sidebar ? null : appBar,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _setup
              ? _setupView()
              : LayoutBuilder(
                  builder: (_, box) =>
                      _playView(box, header: sidebar ? appBar : null),
                ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _preparing?.cancel();
    c.removeListener(_changed);
    board.premoveNotifier.removeListener(_onPremove);
    board.dispose();
    _seconds.dispose();
    _increment.dispose();
    if (widget.controller == null) {
      unawaited(c.pause().whenComplete(c.dispose));
    }
    super.dispose();
  }
}
