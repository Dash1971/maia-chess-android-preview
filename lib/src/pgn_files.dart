part of '../main.dart';

typedef PgnCollectionParser = Future<PgnCollection> Function(
  String source, {
  void Function(PgnImportProgress)? onProgress,
});

enum PgnDestination { automatic, analysis, recentGames }

class PgnFiles {
  static PgnCollectionParser? _testParser;

  @visibleForTesting
  static void setTestParser(PgnCollectionParser? parser) {
    assert(() {
      _testParser = parser;
      return true;
    }());
  }

  static Future<void> export(
    BuildContext context,
    String pgn, {
    bool share = false,
    String? failureMessage,
    bool includeAnalysis = true,
  }) async {
    try {
      if (!includeAnalysis) pgn = await _withoutAnalysis(pgn);
      if (!context.mounted) return;
      final saved = await maiaEngineChannel.invokeMethod<Object>(
        share ? 'sharePgn' : 'savePgnFile',
        {'pgn': pgn, if (share) 'shareTitle': l10n(context).sharePgn},
      );
      if (context.mounted && !share && saved == true) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n(context).pgnSaved)));
      }
    } catch (error, stack) {
      unawaited(AppDiagnostics.record('pgn-export', error, stack));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failureMessage ?? l10n(context).pgnExportFailed),
          ),
        );
      }
    }
  }

  static Future<String> _withoutAnalysis(String pgn) =>
      Isolate.run(() => PgnAnalysisAnnotations.withoutAnalysis(pgn));

  static Future<void> copyToClipboard(
    State<StatefulWidget> owner,
    String text, {
    bool fen = false,
    bool includeAnalysis = true,
  }) async {
    if (!fen && !includeAnalysis) text = await _withoutAnalysis(text);
    await Clipboard.setData(ClipboardData(text: text));
    if (owner.mounted) {
      ScaffoldMessenger.of(owner.context).showSnackBar(
        SnackBar(
          content: Text(
            fen ? l10n(owner.context).copied : l10n(owner.context).pgnCopied,
          ),
        ),
      );
    }
  }

  static Future<AnalysisSession?> importText(
    BuildContext context,
    String text, {
    PgnDestination destination = PgnDestination.automatic,
    Future<void> Function(AnalysisSession session)? onAnalyze,
    Future<void> Function(PgnCollection collection)? onChooseGame,
    bool confirmImport = false,
  }) async {
    if (destination == PgnDestination.analysis && onAnalyze == null) {
      throw ArgumentError('Analysis imports require an analysis handoff.');
    }
    if (!context.mounted) return null;
    final progress = ValueNotifier<double>(0);
    final visible = ValueNotifier<bool>(false);
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = _PgnProgressRoute(
      visible: visible,
      progress: progress,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
    );
    // Retain the existing input/Back guard immediately, without displaying or
    // dimming anything until the import has lasted 300 ms.
    unawaited(navigator.push(route));
    final reveal = Timer(const Duration(milliseconds: 300), route.reveal);
    PgnImportResult? result;
    try {
      final parser = destination == PgnDestination.analysis
          ? PgnCollection.listForAnalysis
          : _testParser ?? PgnCollection.parse;
      final collection = await parser(
        text,
        onProgress: (update) => progress.value = update.fraction / 2,
      );
      progress.value = 0.5;
      if (confirmImport) {
        reveal.cancel();
        route.hide();
        if (!context.mounted) return null;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            scrollable: true,
            title: Text(l10n(dialog).confirmPgnImport(collection.games.length)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(l10n(dialog).cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(l10n(dialog).importAction),
              ),
            ],
          ),
        );
        if (confirmed != true || !context.mounted) return null;
        route.reveal();
      }
      if (destination == PgnDestination.analysis ||
          (destination == PgnDestination.automatic &&
              collection.games.length == 1)) {
        if (collection.games.length > 1) {
          reveal.cancel();
          if (navigator.mounted && route.isActive) navigator.removeRoute(route);
          if (!context.mounted) return null;
          if (onChooseGame != null) {
            await onChooseGame(collection);
          } else {
            await Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    PgnGamesPage(collection: collection, onAnalyze: onAnalyze!),
              ),
            );
          }
          return null;
        }
        final session = await AnalysisSession.fromPgnAsync(
          collection.games.single,
        );
        progress.value = 1;
        if (onAnalyze != null) {
          reveal.cancel();
          if (navigator.mounted && route.isActive) navigator.removeRoute(route);
          if (context.mounted) await onAnalyze(session);
          return null;
        }
        return session;
      }
      if (!context.mounted) return null;
      result = await ActiveSessionStore.importCollection(
        collection,
        onProgress: (update) => progress.value = 0.5 + update.fraction / 2,
      );
    } finally {
      reveal.cancel();
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
      progress.dispose();
      visible.dispose();
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result.duplicates == 0
                  ? l10n(context).pgnCollectionImported(result.imported)
                  : l10n(context).pgnCollectionImportSummary(
                      result.imported,
                      result.duplicates,
                    ),
            ),
          ),
        );
    }
    return null;
  }

  static Future<AnalysisSession?> open(
    BuildContext context, {
    PgnDestination destination = PgnDestination.analysis,
    Future<void> Function(AnalysisSession session)? onAnalyze,
    Future<void> Function(PgnCollection collection)? onChooseGame,
  }) async {
    final text = await maiaEngineChannel.invokeMethod<String>('openPgnFile');
    return text == null || !context.mounted
        ? null
        : importText(
            context,
            text,
            destination: destination,
            onAnalyze: onAnalyze,
            onChooseGame: onChooseGame,
          );
  }
}

/// Select a game for analysis without adding the collection to saved games.
class PgnGamesPage extends StatefulWidget {
  const PgnGamesPage({
    required this.collection,
    required this.onAnalyze,
    this.initialQuery = '',
    this.initialScrollOffset = 0,
    super.key,
  });
  final PgnCollection collection;
  final Future<void> Function(AnalysisSession session) onAnalyze;
  final String initialQuery;
  final double initialScrollOffset;

  @override
  State<PgnGamesPage> createState() => _PgnGamesPageState();
}

class _PgnGamesPageState extends State<PgnGamesPage> {
  late String _query = widget.initialQuery.trim().toLowerCase();
  late final _search = TextEditingController(text: widget.initialQuery);
  late final _scroll = ScrollController(
    initialScrollOffset: widget.initialScrollOffset,
  );
  bool _opening = false;

  Map<String, dynamic> get checkpoint => {
    'kind': 'chooser',
    'games': widget.collection.games,
    'query': _search.text,
    'offset': _scroll.hasClients ? _scroll.offset : 0.0,
  };

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _player(Map<String, String> headers, String color) => [
    if (headers['${color}Title'] case final String title
        when title.isNotEmpty && title != '-')
      title,
    headers[color] ?? '?',
    if (int.tryParse(headers['${color}Elo'] ?? '') case final int rating)
      '($rating)',
  ].join(' ');

  String _players(Map<String, String> headers) =>
      '${_player(headers, 'White')} vs ${_player(headers, 'Black')} '
      '${headers['Result'] ?? ''}';

  String _details(Map<String, String> headers) {
    bool known(String? value) =>
        value != null && value.isNotEmpty && value != '?';
    final event = headers['Event'];
    final round = headers['Round'];
    return [
      if (known(event)) known(round) ? '$event ($round)' : event,
      if (known(headers['Site'])) headers['Site'],
      if (known(headers['Date'])) headers['Date'],
    ].join(' • ');
  }

  Future<void> _openGame(int index) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      // Keep this route (and its search/scroll) underneath each analysis.
      // Only the selected game's moves and variations are validated.
      await PgnFiles.importText(
        context,
        widget.collection.games[index],
        destination: PgnDestination.analysis,
        onAnalyze: widget.onAnalyze,
      );
    } catch (error, stack) {
      unawaited(AppDiagnostics.record('pgn-analysis-selection', error, stack));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is pg.PgnPlyLimitException
                  ? l10n(context).pgnTooManyMoves
                  : l10n(context).pgnLoadFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collection = widget.collection;
    final indices = [
      for (var i = 0; i < collection.games.length; i++)
        if (_query.isEmpty ||
            '${_players(collection.headers[i])} ${collection.headers[i].values.join(' ')}'
                .toLowerCase()
                .contains(_query))
          i,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n(context).pgnGameCount(collection.games.length)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (collection.games.length > 5)
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  key: const ValueKey('pgn-games-search'),
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: MaterialLocalizations.of(context)
                        .searchFieldLabel,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
              ),
            Expanded(
              child: ListView.separated(
                controller: _scroll,
                itemCount: indices.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, row) {
                  final index = indices[row];
                  final headers = collection.headers[index];
                  final details = _details(headers);
                  return ListTile(
                    key: ValueKey('pgn-game-$index'),
                    leading: Text(displayNumber(context, index + 1)),
                    title: Text(_players(headers)),
                    subtitle: details.isEmpty ? null : Text(details),
                    onTap: _opening ? null : () => _openGame(index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The transparent route preserves the existing busy guard for quick imports.
/// Revealing it changes only the dialog and dimming, not navigation state.
class _PgnProgressRoute extends RawDialogRoute<void> {
  _PgnProgressRoute({
    required ValueNotifier<bool> visible,
    required ValueNotifier<double> progress,
    required CapturedThemes themes,
  }) : _visible = visible,
       super(
         barrierDismissible: false,
         transitionDuration: Duration.zero,
         traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
         pageBuilder: (context, _, _) => PopScope(
           canPop: false,
           child: ValueListenableBuilder<bool>(
             valueListenable: visible,
             builder: (context, shown, _) => shown
                 ? themes.wrap(
                     SafeArea(
                       child: AlertDialog(
                         title: Text(l10n(context).pgnImportProgress),
                         content: ValueListenableBuilder<double>(
                           valueListenable: progress,
                           builder: (context, value, _) =>
                               LinearProgressIndicator(
                                 key: const ValueKey('pgn-import-progress'),
                                 value: value,
                                 semanticsLabel: l10n(context)
                                     .pgnImportProgress,
                               ),
                         ),
                       ),
                     ),
                   )
                 : const SizedBox.shrink(),
           ),
         ),
       );

  final ValueNotifier<bool> _visible;
  @override
  Color? get barrierColor =>
      _visible.value ? Colors.black54 : Colors.transparent;

  void reveal() => _setVisible(true);
  void hide() => _setVisible(false);
  void _setVisible(bool value) {
    if (!isActive) return;
    _visible.value = value;
    changedInternalState();
  }
}

class PgnImportResult {
  const PgnImportResult(this.imported, this.duplicates);
  final int imported;
  final int duplicates;
}

class PgnImportProgress {
  const PgnImportProgress(this.completed, this.total);
  final int completed;
  final int total;
  double get fraction => total == 0 ? 0 : (completed / total).clamp(0, 1);
}

class PgnExportTooLarge implements Exception {
  const PgnExportTooLarge();
}

class PgnExportGameTooLarge implements Exception {
  const PgnExportGameTooLarge();
}

/// Bounded PGN framing shared by archive validation and lazy analysis listing.
/// Comments and variations cannot create game boundaries.
class PgnCollection {
  PgnCollection._(this.games, this.headers);
  final List<String> games;
  final List<Map<String, String>> headers;

  /// Keep each previously framed record separate, including unfinished games.
  static Future<PgnCollection> fromRecords(List<String> records) {
    final captured = List<String>.of(records);
    return Isolate.run(() {
      final headers = <Map<String, String>>[];
      var bytes = 0;
      for (final record in captured) {
        bytes += utf8.encode(record).length;
        if (bytes > AnalysisSession.maxPgnBytes) {
          throw const FormatException('PGN collection is too large.');
        }
        final games = <pg.PgnReadGame>[];
        pg.visitPgnGames(record, parseMoves: false, onGame: games.add);
        if (games.length != 1) {
          throw const FormatException('Invalid saved PGN game record.');
        }
        headers.add(Map.unmodifiable(games.single.game.headers));
      }
      if (headers.isEmpty) {
        throw const FormatException('Missing saved PGN games.');
      }
      return PgnCollection._(
        List.unmodifiable(captured),
        List.unmodifiable(headers),
      );
    });
  }

  static Future<PgnCollection> parse(
    String source, {
    void Function(PgnImportProgress)? onProgress,
  }) => _parseAsync(source, onProgress, validateMoves: true);

  /// Read headers without replaying any game's moves. Each selected game is
  /// strictly validated before opening; archive import still validates them all.
  static Future<PgnCollection> listForAnalysis(
    String source, {
    void Function(PgnImportProgress)? onProgress,
  }) => _parseAsync(source, onProgress, validateMoves: false);

  static Future<PgnCollection> _parseAsync(
    String source,
    void Function(PgnImportProgress)? onProgress, {
    required bool validateMoves,
  }) async {
    if (onProgress == null) return _runParser(source, null, validateMoves);
    final port = ReceivePort();
    final finished = Completer<void>();
    final subscription = port.listen((message) {
      final values = message as List<int>;
      onProgress(PgnImportProgress(values[0], values[1]));
      if (values[0] == values[1] && !finished.isCompleted) finished.complete();
    });
    try {
      onProgress(PgnImportProgress(0, source.length));
      final parsed = await _runParser(source, port.sendPort, validateMoves);
      // Drain the worker's ordered progress stream before handing off phases.
      await finished.future;
      onProgress(const PgnImportProgress(1, 1));
      return parsed;
    } finally {
      port.close();
      await subscription.cancel();
    }
  }

  // Keep this closure separate from callbacks/ports in the coordinating isolate.
  static Future<PgnCollection> _runParser(
    String source,
    SendPort? progress,
    bool validateMoves,
  ) => Isolate.run(() => _parse(source, progress, validateMoves));

  static PgnCollection _parse(
    String source,
    SendPort? progress,
    bool validateMoves,
  ) {
    if (source.codeUnits.any(
      (c) => (c < 32 && c != 9 && c != 10 && c != 13) || (c >= 127 && c <= 159),
    )) {
      throw const FormatException('PGN contains binary data.');
    }
    final games = <String>[];
    final headers = <Map<String, String>>[];
    final reports = Stopwatch()..start();
    void report(int end, {bool force = false}) {
      if (progress != null && (force || reports.elapsedMilliseconds >= 40)) {
        progress.send(<int>[end, source.length]);
        reports.reset();
      }
    }

    pg.visitPgnGames(
      source,
      parseMoves: validateMoves,
      importing: true,
      onGame: (parsed) {
        // Ignore non-game footers, but retain real headered empty/FEN games.
        if (!parsed.hasContent) return;
        if (validateMoves) {
          NativeTree._fromParsedPgn(parsed.game);
          pg.validatePgnWork(parsed.game.makePgn().trim());
        }
        games.add(parsed.raw);
        headers.add(Map.unmodifiable(parsed.game.headers));
        report(parsed.endOffset, force: games.length == 1);
      },
      onProgress: report,
    );
    if (games.isEmpty) throw const FormatException('The PGN contains no game.');
    report(source.length, force: true);
    return PgnCollection._(
      List.unmodifiable(games),
      List.unmodifiable(headers),
    );
  }
}

/// Match Android's 5 MiB PGN export limit, including UTF-8 and separators.
/// Imports and individual games use the same 5 MiB limit.
/// Read and validate one game at a time; only the bounded combined PGN is retained.
class RecentGamesPgn {
  static const maxBytes = AnalysisSession.maxPgnBytes;

  static Future<String> export(
    List<String> orderedIds,
    Future<String?> Function(String id) readPgn, {
    bool includeAnalysis = true,
  }) async {
    if (orderedIds.isEmpty || orderedIds.toSet().length != orderedIds.length) {
      throw const FormatException(
        'Expected a nonempty selection of unique games.',
      );
    }
    final output = StringBuffer();
    var bytes = 0;
    for (final id in orderedIds) {
      final source = await readPgn(id);
      if (source == null || source.trim().isEmpty) {
        throw const FormatException(
          'A selected game is missing or unreadable.',
        );
      }
      if (source.length > AnalysisSession.maxPgnBytes ||
          utf8.encode(source).length > AnalysisSession.maxPgnBytes) {
        throw const PgnExportGameTooLarge();
      }
      final game = await Isolate.run(
        () => _singleGame(source, includeAnalysis: includeAnalysis),
      );
      final gameBytes = utf8.encode(game).length;
      if (gameBytes > maxBytes) throw const PgnExportGameTooLarge();
      bytes += gameBytes;
      if (bytes > maxBytes) throw const PgnExportTooLarge();
      output.write(game);
    }
    return output.toString();
  }

  static String _singleGame(String source, {bool includeAnalysis = true}) {
    final text = source.trim();
    // Existing parser checks tokens, starting position and every variation,
    // preserving supported headers, comments, NAGs, clocks and branch structure.
    final normalized = AnalysisSession.fromPgn(text).pgn;
    return '${includeAnalysis ? normalized : PgnAnalysisAnnotations.withoutAnalysis(normalized)}\n\n';
  }
}
