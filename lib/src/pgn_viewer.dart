part of '../main.dart';

/// External documents reuse Analysis, without constructing a playing session.
class ExternalPgnViewer extends StatefulWidget {
  const ExternalPgnViewer({
    this.maiaEvaluator,
    this.maiaPolicyEvaluator,
    super.key,
  });

  final Future<String?> Function(List<String>, int)? maiaEvaluator;
  final Future<List<double>?> Function(List<String>, int)? maiaPolicyEvaluator;

  @override
  State<ExternalPgnViewer> createState() => _ExternalPgnViewerState();
}

class _ExternalPgnViewerState extends State<ExternalPgnViewer> {
  bool _reading = false, _requested = false, _presented = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    maiaEngineChannel.setMethodCallHandler((call) async {
      if (call.method == 'pgnReceived') await _open();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_open()));
  }

  Future<void> _open() async {
    if (!mounted || _presented) return;
    if (_reading) {
      _requested = true;
      return;
    }
    _reading = true;
    _requested = false;
    try {
      final text = await maiaEngineChannel.invokeMethod<String>(
        'getPendingPgn',
      );
      if (text == null || !mounted) return;
      final preferences = await SharedPreferences.getInstance();
      if (!mounted) return;
      final elo = _readMaiaRatingPreference(
        preferences,
        'analysisElo',
        fallback: defaultMaiaAnalysisElo,
      );
      final secondElo =
          _readValidatedPreference<bool>(
            preferences,
            secondMaiaEnabledPreferenceKey,
            fallback: false,
          )
          ? _readMaiaRatingPreference(
              preferences,
              secondMaiaEloPreferenceKey,
              fallback: defaultSecondMaiaElo,
            )
          : null;
      final history = _readValidatedPreference<bool>(
        preferences,
        'maiaUseMoveHistoryV1',
        fallback: false,
      );
      Future<void> analyze(AnalysisSession session, NativeTree tree) async {
        _presented = true;
        await _pushChildAnalysis(
          context,
          session,
          initialTree: tree,
          maiaElo: elo,
          secondMaiaElo: secondElo,
          useMoveHistory: history,
          gameAnalysisQuality: GameAnalysisQuality.fast,
          maiaEvaluator: widget.maiaEvaluator,
          maiaPolicyEvaluator: widget.maiaPolicyEvaluator,
        );
      }

      await PgnFiles.importText(
        context,
        text,
        destination: PgnDestination.analysis,
        onAnalyze: analyze,
        onChooseGame: (collection) async {
          _presented = true;
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) =>
                  PgnGamesPage(collection: collection, onAnalyze: analyze),
            ),
          );
        },
      );
      // Back from the document (or Cancel while parsing) returns to its sender.
      if (mounted) await SystemNavigator.pop();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is pg.PgnPlyLimitException
              ? l10n(context).pgnTooManyMoves
              : l10n(context).couldNotOpenPgn,
        );
      }
    } finally {
      _reading = false;
      if (mounted && _requested && !_presented) unawaited(_open());
    }
  }

  @override
  void dispose() {
    maiaEngineChannel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(SystemNavigator.pop());
    },
    child: Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: SystemNavigator.pop),
        title: Text(l10n(context).analysisBoard),
      ),
      body: Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Text(_error!),
      ),
    ),
  );
}
