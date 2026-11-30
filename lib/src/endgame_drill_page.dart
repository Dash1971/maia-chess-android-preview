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

// Used only when leaving the drill route, not when returning to its setup.
Future<bool> _confirmUnsavedDrillExit(
  BuildContext context,
  EndgameDrillController drill,
) async {
  if (!drill.hasUnsavedChanges) return true;
  final s = l10n(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(s.leaveCurrentGame),
          content: Text(s.drillLeaveUnsaved),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.continueAction),
            ),
          ],
        ),
      ) ??
      false;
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
  final _seconds = TextEditingController(text: '90'),
      _increment = TextEditingController(text: '0');
  EndgameKind _kind = EndgameKind.pawnWin;
  bool _noPawns = false,
      _setup = true,
      _loading = true,
      _spinner = false,
      _setupError = false,
      _leaving = false;
  int _elo = 1600;
  String _time = '30';
  final Map<String, Map<String, dynamic>> _times = {};
  Timer? _preparing;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    c.addListener(_changed);
    unawaited(_load());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_setup && state != AppLifecycleState.resumed) c.cancelPreparation();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      await c.restore();
      if (c.hasAttempt && c.finished) {
        _setup = false;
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

  Future<void> _retryStorage() async {
    final archive = c._archiveRequested;
    if (await c.retryStorage() && mounted) {
      if (archive) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n(context).drillSaved)));
      }
      if (c.hasAttempt && c.finished) setState(() => _setup = false);
    }
  }

  Future<void> _leaveSetup() async {
    if (_leaving || c.busy) return;
    _leaving = true;
    try {
      // Space may have been freed since the last failed write. Avoid asking
      // about data loss when the latest attempt can now be saved.
      if (c.hasUnsavedChanges) await c.persistGame(c.gameRecord, c.attemptId!);
      if (!mounted || !await _confirmUnsavedDrillExit(context, c) || !mounted) {
        return;
      }
      Navigator.of(context).pop();
    } finally {
      _leaving = false;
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

  @override
  Widget build(BuildContext context) {
    if (!_loading && !_setup && c.hasAttempt) {
      return GamePage(
        key: const ValueKey('drill-game'),
        drill: c,
        onDrillExit: (home) {
          if (!mounted) return;
          setState(() => _setup = true);
          if (home) Navigator.of(context).popUntil((route) => route.isFirst);
        },
        maiaEvaluator: c.evaluator == null
            ? null
            : (history, elo) async {
                final values = await c.evaluator!(history, elo);
                if (values == null) throw StateError('Maia unavailable');
                return values;
              },
        clockFactory: c.clockFactory,
        humanTimingRandom: c.timingRandom,
      );
    }
    return PopScope(
      canPop: (!c.busy || c.preparationCancelled) && !c.hasUnsavedChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (c.busy) {
          c.cancelPreparation();
        } else {
          unawaited(_leaveSetup());
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n(context).endgameDrills)),
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _setupView(),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _preparing?.cancel();
    c.removeListener(_changed);
    _seconds.dispose();
    _increment.dispose();
    if (widget.controller == null) c.dispose();
    super.dispose();
  }
}
