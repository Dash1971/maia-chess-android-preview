part of '../main.dart';

Object? _sessionPgn(Map? data) {
  final session = data?['session'];
  final tree = data?['tree'];
  final pgn =
      data?['pgn'] ??
      (session is Map ? session['pgn'] : null) ??
      (tree is Map ? tree['pgn'] : null);
  return pgn;
}

/// A saved game keeps one copy of its moves (#461): its tree, or the original
/// PGN when it has none. Export builds the PGN the way Review does.
String? _savedGamePgn(Map? data) {
  if (data?['tree'] case final Map tree) {
    return NativeTree.fromJson(tree).exportPlayed();
  }
  final pgn = _sessionPgn(data);
  return pgn is String ? pgn : null;
}

class RecentSession {
  RecentSession(this.id, this.updatedAt, this.data, {GameHistory? history})
    : history = history ?? GameHistory.fromLegacy(data);
  final GameHistory history;
  final String id;
  final DateTime updatedAt;
  final Map<String, dynamic> data;
  bool get isIncomplete => resultLabel == 'Incomplete';
  bool get isDrill => data['drillAttemptId'] is String;

  /// Read only the header block, never Result-like text in comments/variations.
  /// Null means ambiguous/malformed; '*' means no completed result is known.
  String? get _pgnResult {
    final source = _sessionPgn(data);
    if (source == null) return '*';
    if (source is! String) return null;
    final headers = source.substring(0, min(source.length, 8192));
    final tag = RegExp(r'\s*\[([A-Za-z0-9_]+)\s+"((?:[^"\\]|\\.)*)"\s*\]');
    var offset = headers.startsWith('\uFEFF') ? 1 : 0;
    String? result;
    while (true) {
      final match = tag.matchAsPrefix(headers, offset);
      if (match == null) break;
      offset = match.end;
      if (match[1] == 'Result') {
        if (result != null) {
          return null; // Duplicate tags are not authoritative.
        }
        result = match[2];
      }
    }
    final remainder = headers.substring(offset).trimLeft();
    if (remainder.startsWith('[') ||
        (remainder.isEmpty && source.length > headers.length)) {
      return null; // Malformed or truncated header block.
    }
    return result == null || result == '*' || _isFinalResult(result)
        ? result ?? '*'
        : null;
  }

  String get title {
    if (data['importedPgn'] == true) {
      return '${data['importedWhite'] ?? 'White'} — ${data['importedBlack'] ?? 'Black'}';
    }
    final maia = 'Maia ${data['elo'] ?? 1600}';
    final playerIsWhite = data['playerIsWhite'];
    return playerIsWhite is! bool || playerIsWhite
        ? 'Player — $maia'
        : '$maia — Player';
  }

  String localizedTitle(BuildContext context) {
    final strings = l10n(context);
    if (data['importedPgn'] == true) {
      return '${data['importedWhite'] ?? strings.white} — ${data['importedBlack'] ?? strings.black}';
    }
    final rating = data['elo'];
    final displayRating = NumberFormat(
      '0',
      strings.localeName,
    ).format(rating is num ? rating : 1600);
    return data['playerIsWhite'] is! bool || data['playerIsWhite'] == true
        ? strings.recentPlayerMaia(displayRating)
        : strings.recentMaiaPlayer(displayRating);
  }

  String localizedResult(BuildContext context) {
    final result = resultLabel;
    return result == 'Incomplete'
        ? l10n(context).recentIncomplete
        : result == 'Completed'
        ? l10n(context).recentCompleted
        : result;
  }

  String get resultLabel {
    if (data['recentState'] == 'incomplete') return 'Incomplete';
    final forcedResult = data['forcedResult'];
    // Resignation/timeouts can override an unfinished PGN. Invalid forced data
    // must not silently fall back to a different historical result.
    if (forcedResult != null) {
      return forcedResult is String && _isFinalResult(forcedResult)
          ? forcedResult
          : 'Completed';
    }
    final importedResult = data['importedResult'];
    if (data['importedPgn'] == true &&
        importedResult is String &&
        _isFinalResult(importedResult)) {
      return importedResult;
    }
    final result = _pgnResult;
    if (result != null && _isFinalResult(result)) return result;
    return data['recentState'] == null && result == '*'
        ? 'Incomplete'
        : 'Completed';
  }

  RecentGameOutcome get outcome => data['importedPgn'] == true
      ? RecentGameOutcome.unknown
      : switch (resultLabel) {
          'Incomplete' => RecentGameOutcome.incomplete,
          '1/2-1/2' => RecentGameOutcome.draw,
          '1-0' => switch (data['playerIsWhite']) {
            true => RecentGameOutcome.win,
            false => RecentGameOutcome.loss,
            _ => RecentGameOutcome.unknown,
          },
          '0-1' => switch (data['playerIsWhite']) {
            false => RecentGameOutcome.win,
            true => RecentGameOutcome.loss,
            _ => RecentGameOutcome.unknown,
          },
          _ => RecentGameOutcome.unknown,
        };

  static bool _isFinalResult(String result) =>
      result == '1-0' || result == '0-1' || result == '1/2-1/2';
}

/// Presentation only: no mutation of saved games or persisted statistics.
enum RecentGameOutcome {
  win,
  loss,
  draw,
  incomplete,
  unknown;

  Color? colorFor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (this) {
      win => Color(dark ? 0xff81c784 : 0xff286332),
      loss => Color(dark ? 0xffe99b98 : 0xffa13232),
      draw => Color(dark ? 0xffbdbdbd : 0xff616161),
      incomplete => Color(dark ? 0xff8cbbd9 : 0xff326480),
      unknown => null,
    };
  }
}

/// Insert a styled result through the localization placeholder, so translated
/// date/result order and punctuation remain owned by the existing message.
Widget _recentResultSubtitle(
  BuildContext context,
  RecentSession game,
  String date,
) {
  final strings = l10n(context);
  final result = game.localizedResult(context);
  final outcome = game.outcome;
  final description = switch (outcome) {
    RecentGameOutcome.win => strings.recentWinResult(result),
    RecentGameOutcome.loss => strings.recentLossResult(result),
    RecentGameOutcome.draw => strings.recentDrawResult(result),
    _ => result,
  };
  const marker = '\uFFFC';
  final parts = strings.recentGameSummary(marker, date).split(marker);
  return Text.rich(
    TextSpan(
      children: [
        for (var index = 0; index < parts.length; index++) ...[
          if (index > 0)
            TextSpan(
              text: result,
              style: TextStyle(color: _recentResultColor(context, game)),
            ),
          TextSpan(text: parts[index]),
        ],
      ],
    ),
    semanticsLabel: strings.recentGameSummary(description, date),
  );
}

Color? _recentResultColor(BuildContext context, RecentSession game) =>
    game.data['importedPgn'] == true
    ? null
    : game.isIncomplete
    ? Theme.of(context).colorScheme.onSurfaceVariant
    : game.outcome.colorFor(Theme.of(context).brightness);

String _recentGameDate(BuildContext context, DateTime? date) => date == null
    ? l10n(context).dateUnknown
    : '${date.year.toString().padLeft(4, '0')}/'
          '${date.month.toString().padLeft(2, '0')}/'
          '${date.day.toString().padLeft(2, '0')}';

/// Saved games are rows in one SQLite `game` table, in the shape of Lichess's
/// `game_storage.dart`. The live game is one plain JSON file, like Lichess's
/// `offline_computer_game_storage.dart`.
class SessionRepository {
  SessionRepository(this.directory) : _inline = false, _inMemory = false;

  /// Tests decode on the calling isolate. [inMemory] keeps the database in
  /// memory for widget tests whose files live in a memory file system.
  @visibleForTesting
  SessionRepository.forTesting(this.directory, {this._inMemory = false})
    : _inline = true;

  final Directory directory;
  final bool _inline;
  final bool _inMemory;
  Future<void>? _tail;
  sql.Database? _database;
  Future<sql.Database>? _opening;
  String? _activeId;
  Map<String, dynamic>? _activeEnvelope;
  bool _activeLoaded = false;
  bool _unreadableNotice = false;
  bool _updateFailedNotice = false;
  final _noticedUnreadable = <String>{};

  static const _table = 'game';
  static final _memoryDatabases = <String, sql.Database>{};

  /// Forget in-memory test databases between widget tests.
  @visibleForTesting
  static void resetTestDatabases() => _memoryDatabases.clear();

  /// The saved-games database, for tests that make a write fail.
  @visibleForTesting
  Future<sql.Database> get databaseForTesting => _db;

  /// True while the one-time move of old saved-game files has taken over a
  /// second. Home shows a short "Updating your saved games…" line meanwhile.
  static final updatingSavedGames = ValueNotifier<bool>(false);

  /// The notice shows once per item per app run.
  void _noteUnreadable(Iterable<String> keys) {
    for (final key in keys) {
      if (_noticedUnreadable.add(key)) _unreadableNotice = true;
    }
  }

  bool takeUnreadableNotice() {
    final pending = _unreadableNotice;
    _unreadableNotice = false;
    return pending;
  }

  bool takeUpdateFailedNotice() {
    final pending = _updateFailedNotice;
    _updateFailedNotice = false;
    return pending;
  }

  void _rememberActive(Map<String, dynamic>? envelope) {
    // Freeze legacy history from the original payload before exposing any data
    // to a screen or replacing it with an edited autosave snapshot.
    _activeEnvelope =
        envelope != null && GameHistory.gameData(envelope['data']) != null
        ? _withHistory(envelope)
        : envelope;
    _activeLoaded = true;
    _activeId =
        envelope != null &&
            (envelope['data'] != null || envelope.containsKey('gameHistory'))
        ? envelope['id'] as String
        : null;
  }

  Future<Map<String, dynamic>?> _current() async {
    if (!_activeLoaded) _rememberActive(await _readActive());
    return _activeEnvelope;
  }

  static Map<String, dynamic> _withHistory(Map<String, dynamic> envelope) {
    if (GameHistory.gameData(envelope['data']) == null) {
      return {...envelope}..remove('gameHistory');
    }
    // Presence, including an explicitly unknown date, is authoritative.
    if (envelope.containsKey('gameHistory')) return envelope;
    return {
      ...envelope,
      'gameHistory': GameHistory.fromLegacy(envelope['data']).toJson(),
    };
  }

  /// One operation at a time. The first one opens the database, which also
  /// moves any old saved-game files into it.
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = Completer<T>();
    late final Future<void> pending;
    pending = (_tail ?? Future<void>.value()).then((_) async {
      try {
        await _db;
        result.complete(await action());
      } catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        if (identical(_tail, pending)) _tail = null;
      }
    });
    _tail = pending;
    return result.future;
  }

  // Keep the opened database, not a pending result, so later calls never wait
  // on an earlier zone. A failed open (for example, a full disk) is retried.
  Future<sql.Database> get _db async {
    if (_database case final db?) return db;
    final opening = _opening ??= _openDatabase();
    try {
      return _database = await opening;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  Future<sql.Database> _openDatabase() async {
    final options = sql.OpenDatabaseOptions(
      version: 1,
      singleInstance: !_inMemory,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE $_table('
        'id TEXT PRIMARY KEY NOT NULL, '
        'lastModified TEXT NOT NULL, '
        'data TEXT NOT NULL)',
      ),
    );
    final sql.Database db;
    if (_inMemory) {
      db = _memoryDatabases[directory.path] ??= await sql.databaseFactory
          .openDatabase(sql.inMemoryDatabasePath, options: options);
    } else {
      await directory.create(recursive: true);
      db = await sql.databaseFactory.openDatabase(
        '${directory.path}/games.db',
        options: options,
      );
    }
    await _moveOldFiles(db);
    return db;
  }

  // -- Envelopes -------------------------------------------------------------

  /// Null when the value is not a saved game this version can read.
  static Map<String, dynamic>? _envelope(Object? decoded) {
    if (decoded is Map &&
        decoded.containsKey('version') &&
        decoded['version'] != 1) {
      throw UnsupportedSessionFormatException('envelope', decoded['version']);
    }
    if (decoded is! Map ||
        decoded['version'] != 1 ||
        decoded['id'] is! String ||
        !RegExp(r'^[0-9a-z-]+$').hasMatch(decoded['id'] as String) ||
        (decoded['updatedAt'] != null && decoded['updatedAt'] is! String) ||
        (decoded['data'] != null && decoded['data'] is! Map)) {
      return null;
    }
    if (decoded.containsKey('gameHistory')) {
      GameHistory.fromJson(decoded['gameHistory']);
    }
    final data = decoded['data'];
    // Every format generation must be understood before restore or any write.
    validateSessionSchema(data, checkSetup: false);
    if (data is Map && data['pgn'] != null && data['pgn'] is! String) {
      return null;
    }
    return Map<String, dynamic>.from(decoded);
  }

  /// Decodes [source]. The flag is true when it uses a newer, unsupported
  /// format; malformed text is simply null.
  static (Map<String, dynamic>?, bool) _tryDecode(String source) {
    try {
      return (_envelope(jsonDecode(source)), false);
    } on UnsupportedSessionFormatException {
      return (null, true);
    } on FormatException {
      return (null, false);
    }
  }

  Future<String> _encode(Map<String, Object?> envelope) =>
      _inline ? Future.value(jsonEncode(envelope)) : _encodeOffMain(envelope);

  // Isolate work lives in static functions, so no repository state is sent.
  static Future<String> _encodeOffMain(Map<String, Object?> envelope) =>
      Isolate.run(() => jsonEncode(envelope));

  static Future<(Map<String, dynamic>?, bool)> _decodeOffMain(String source) =>
      Isolate.run(() => _tryDecode(source));

  static Future<(List<RecentSession>, List<String>)> _recentOffMain(
    List<(String, String)> rows,
  ) => Isolate.run(() => _recentFrom(rows));

  static Future<(List<Map<String, Object?>>, int, int)> _prepareImportOffMain(
    List<String> existing,
    PgnCollection collection,
    String batch,
    DateTime now,
    SendPort progress,
  ) => Isolate.run(
    () => _prepareImport(existing, collection, batch, now, progress),
  );

  // -- Live game (one plain file) ---------------------------------------------

  File get _active => File('${directory.path}/active.json');

  Future<Map<String, dynamic>?> _readActive() => _readFile(_active);

  /// Like Lichess's offline game storage: null when the file is missing or
  /// can't be read as a saved game.
  Future<Map<String, dynamic>?> _readFile(File file) async {
    final String source;
    try {
      source = await file.readAsString();
    } on Exception {
      return null; // As in Lichess, a file that can't be read is no save.
    }
    final (envelope, unsupported) = _inline
        ? _tryDecode(source)
        : await _decodeOffMain(source);
    if (unsupported) _noteUnreadable([file.path]);
    return envelope;
  }

  Future<void> _writeActive(
    Map<String, Object?> envelope, {
    bool checkSetup = true,
  }) async {
    envelope = _storedOnce(envelope);
    validateSessionSchema(envelope['data'], checkSetup: checkSetup);
    final encoded = await _encode(envelope);
    await directory.create(recursive: true);
    await _active.writeAsString(encoded, flush: true);
    _rememberActive(Map<String, dynamic>.from(envelope));
  }

  // -- Saved games (database rows) --------------------------------------------

  static const _maxGameBytes = 450000;
  static const _maxOldGameBytes = 900000;

  static void _checkId(String id) {
    if (!RegExp(r'^[0-9a-z-]+$').hasMatch(id)) {
      throw const FormatException('Invalid session identifier');
    }
  }

  Future<Map<String, dynamic>?> _readRow(String id) async {
    _checkId(id);
    final rows = await (await _db).query(
      _table,
      columns: ['data'],
      where: 'id = ?',
      whereArgs: [id],
    );
    final source = rows.firstOrNull?['data'] as String?;
    if (source == null) return null;
    final envelope = _tryDecode(source).$1;
    // A row that can't be read is left in place, with the existing notice.
    if (envelope == null) _noteUnreadable(['game:$id']);
    return envelope?['id'] == id ? envelope : null;
  }

  Future<void> _writeRow(
    Map<String, Object?> envelope, {
    bool checkSetup = true,
  }) async {
    envelope = _storedOnce(envelope);
    final id = envelope['id'] as String;
    _checkId(id);
    validateSessionSchema(envelope['data'], checkSetup: checkSetup);
    await (await _db).insert(
      _table,
      _row(id, envelope['updatedAt'] as String?, await _encode(envelope)),
      conflictAlgorithm: sql.ConflictAlgorithm.replace,
    );
  }

  /// Also for the game nested in a Review or drill checkpoint.
  static Map<String, Object?> _storedOnce(Map<String, Object?> envelope) {
    final data = envelope['data'];
    if (data is! Map) return envelope;
    return {
      ...envelope,
      'data': withoutMoveCopies({
        ...data,
        for (final key in const ['activeGame', 'game'])
          if (data[key] case final Map nested) key: withoutMoveCopies(nested),
      }),
    };
  }

  static Map<String, Object?> _row(
    String id,
    String? updatedAt,
    String data,
  ) => {
    'id': id,
    'lastModified':
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0).toIso8601String(),
    'data': data,
  };

  Future<void> _deleteRows(Iterable<String> ids) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.delete(_table, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  // -- One-time move from the old files ---------------------------------------

  Directory get _oldGames => Directory('${directory.path}/games');

  /// Copies every old saved-game file into the database. Each game's old files
  /// are deleted once its row reads back; files that can't be moved stay, and
  /// the next launch tries again. Ids already in the database are skipped, so
  /// an interrupted move is safe to rerun.
  Future<void> _moveOldFiles(sql.Database db) async {
    final activeCopies = [
      File('${_active.path}.previous'),
      File('${_active.path}.pending'),
    ];
    final hasOldGames = await _oldGames.exists();
    var hasActiveCopies = false;
    for (final file in activeCopies) {
      if (await file.exists()) hasActiveCopies = true;
    }
    final staging = <Directory>[
      if (await directory.exists())
        await for (final entry in directory.list(followLinks: false))
          if (entry is Directory &&
              RegExp(r'^\.import-[0-9]+-[0-9]+\.pending$')
                  .hasMatch(entry.path.split('/').last))
            entry,
    ];
    if (!hasOldGames && !hasActiveCopies && staging.isEmpty) return;

    final slow = Timer(
      const Duration(seconds: 1),
      () => updatingSavedGames.value = true,
    );
    try {
      // The live game stays in its file. Older versions kept a backup copy
      // beside it; use that copy only if the main file can't be read.
      if (await _readActive() == null) {
        final previous = await _readFile(activeCopies.first);
        if (previous != null) {
          await _active.writeAsString(jsonEncode(previous), flush: true);
        }
      }

      // Every old game file, with its backup copy as the fallback.
      final names = <String>{};
      if (hasOldGames) {
        await for (final entry in _oldGames.list(
          recursive: true,
          followLinks: false,
        )) {
          if (entry is File &&
              (entry.path.endsWith('.json') ||
                  entry.path.endsWith('.json.previous'))) {
            names.add(entry.path.replaceFirst(RegExp(r'\.previous$'), ''));
          }
        }
      }
      var complete = true;
      var leftBehind = false;
      final moved = <String, String>{}; // old file name -> game id
      await db.transaction((txn) async {
        for (final name in names) {
          final envelope =
              await _readFile(File(name)) ??
              await _readFile(File('$name.previous'));
          if (envelope == null) {
            complete = false;
            continue;
          }
          final id = envelope['id'] as String;
          final data = jsonEncode(envelope);
          // A re-save can double a row, and Android reads at most about 2 MB
          // per row, so a giant old game stays in its file, out of Recent.
          if (utf8.encode(data).length > _maxOldGameBytes) {
            leftBehind = true;
            continue;
          }
          await txn.insert(
            _table,
            _row(id, envelope['updatedAt'] as String?, data),
            conflictAlgorithm: sql.ConflictAlgorithm.ignore,
          );
          moved[name] = id;
        }
      });

      // The check: a game's old files go once its row reads back, so a game
      // deleted later can't come back on a retry. The rest stay for next launch.
      for (final MapEntry(key: name, value: id) in moved.entries) {
        final rows = await db.query(
          _table,
          columns: ['data'],
          where: 'id = ?',
          whereArgs: [id],
        );
        final source = rows.firstOrNull?['data'] as String?;
        if (source == null || _tryDecode(source).$1 == null) {
          complete = false;
          continue;
        }
        for (final file in [File(name), File('$name.previous')]) {
          if (await file.exists()) await file.delete();
        }
      }
      if (!complete) {
        _updateFailedNotice = true;
        return;
      }
      if (hasOldGames && !leftBehind) await _oldGames.delete(recursive: true);
      for (final file in activeCopies) {
        if (await file.exists()) await file.delete();
      }
      // Half-finished imports from older versions were never shown.
      for (final folder in staging) {
        await folder.delete(recursive: true);
      }
    } catch (error, stack) {
      // Keep the remaining old files; the next launch tries again.
      _updateFailedNotice = true;
      unawaited(AppDiagnostics.record('saved-games-update', error, stack));
    } finally {
      slow.cancel();
      updatingSavedGames.value = false;
    }
  }

  // -- Import -----------------------------------------------------------------

  static String? _storedPgn(Map<String, dynamic>? envelope) {
    final data = envelope == null
        ? null
        : _recentGameData(envelope['data'], includeLive: true);
    try {
      return _savedGamePgn(data);
    } catch (_) {
      return null; // One unreadable game must not block every import.
    }
  }

  /// Use the exporter's formatting, without replaying every saved game. Raw
  /// fallback protects metadata or annotations the serializer would discard.
  static String _pgnFingerprint(String pgn) {
    final text = pgn.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    var identity = 'raw:$text';
    try {
      if (text.length <= AnalysisSession.maxPgnBytes) {
        final parsed = pg.readPgnGame(text);
        if (parsed.lossless) identity = 'pgn:${parsed.game.makePgn().trim()}';
      }
    } on FormatException {
      // Malformed legacy records must not become a valid-looking duplicate.
    } on ArgumentError {
      // Includes malformed legacy setup headers rejected by makePgn().
    }
    return crypto.sha256.convert(utf8.encode(identity)).toString();
  }

  /// All new games from one file are written in a single transaction, so an
  /// interrupted import leaves all or none of them.
  Future<PgnImportResult> importCollection(
    PgnCollection collection, {
    void Function(PgnImportProgress)? onProgress,
  }) => _serial(() async {
    final db = await _db;
    final now = DateTime.now().toUtc();
    final batch =
        'import-${now.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
    final existing = [
      for (final row in await db.query(_table, columns: ['data']))
        row['data'] as String,
      if (await _readActive() case final active?) jsonEncode(active),
    ];
    final port = ReceivePort();
    final updates = port.listen((message) {
      if (message is List<int>) {
        onProgress?.call(PgnImportProgress(message[0], message[1]));
      }
    });
    final sender = port.sendPort;
    try {
      final (rows, added, duplicates) = _inline
          ? _prepareImport(existing, collection, batch, now, sender)
          : await _prepareImportOffMain(
              existing,
              collection,
              batch,
              now,
              sender,
            );
      if (rows.isNotEmpty) {
        await db.transaction((txn) async {
          final writes = txn.batch();
          for (final row in rows) {
            writes.insert(
              _table,
              row,
              conflictAlgorithm: sql.ConflictAlgorithm.replace,
            );
          }
          await writes.commit(noResult: true);
        });
      }
      onProgress?.call(const PgnImportProgress(1, 1));
      return PgnImportResult(added, duplicates);
    } finally {
      port.close();
      await updates.cancel();
    }
  });

  static (List<Map<String, Object?>>, int, int) _prepareImport(
    List<String> existing,
    PgnCollection collection,
    String batch,
    DateTime now,
    SendPort progress,
  ) {
    final total = existing.length + 2 * collection.games.length;
    var completed = 0;
    final timer = Stopwatch()..start();
    void report({bool force = false}) {
      if (force || timer.elapsedMilliseconds >= 40) {
        progress.send(<int>[completed, total]);
        timer.reset();
      }
    }

    report(force: true);
    final seen = <String>{};
    for (final source in existing) {
      final entry = _tryDecode(source).$1;
      final pgn = _storedPgn(entry);
      final data = entry == null
          ? null
          : _recentGameData(entry['data'], includeLive: true);
      if (pgn != null) {
        seen.add(_pgnFingerprint(pgn));
        if (data?['importFingerprint'] case final String fingerprint) {
          seen.add(fingerprint);
        }
      }
      completed++;
      report();
    }
    final selected = <int>[];
    var tooLarge = 0;
    for (var i = 0; i < collection.games.length; i++) {
      // Android reads at most about 2 MB per saved row. Escaped quotes can double
      // the PGN, and a re-save stores it twice, so skip games over 450 KB.
      if (utf8.encode(collection.games[i]).length > _maxGameBytes) {
        tooLarge++;
      } else if (seen.add(_pgnFingerprint(collection.games[i]))) {
        selected.add(i);
      }
      completed++;
      report();
    }
    final duplicates = collection.games.length - selected.length - tooLarge;
    completed += duplicates + tooLarge;
    final rows = <Map<String, Object?>>[];
    final maiaName = RegExp(r'^Maia-3 79M \(([0-9]{3,4})\)$');
    for (final i in selected) {
      final pgn = collection.games[i];
      final headers = collection.headers[i];
      final result = headers['Result'] ?? '*';
      final whiteMaia = maiaName.firstMatch(headers['White'] ?? '');
      final blackMaia = maiaName.firstMatch(headers['Black'] ?? '');
      final maia = whiteMaia ?? blackMaia;
      final maiaRating = maia == null
          ? null
          : _decodeMaiaRating(int.tryParse(maia[1]!));
      final data = <String, Object?>{
        'schema': 1,
        'type': 'game',
        'pgn': pgn,
        'recentState': result == '*' ? 'incomplete' : 'completed',
        'clockPaused': true,
        'importedPgn': true,
        // Reuse the import parser's result; keep the original PGN untouched.
        'importedResult': result,
        'importFingerprint': _pgnFingerprint(pgn),
        'importedWhite': ?headers['White'],
        'importedBlack': ?headers['Black'],
        if (maiaRating != null && (whiteMaia == null || blackMaia == null)) ...{
          'playerIsWhite': blackMaia != null,
          'elo': maiaRating,
        },
      };
      validateSessionSchema(data);
      final id =
          '$batch-${(collection.games.length - i).toString().padLeft(8, '0')}';
      final envelope = _withHistory({
        'version': 1,
        'id': id,
        'updatedAt': now.toIso8601String(),
        'data': data,
      });
      rows.add(_row(id, now.toIso8601String(), jsonEncode(envelope)));
      completed++;
      report();
    }
    progress.send(<int>[total, total]);
    return (rows, selected.length, duplicates);
  }

  // -- Live game operations ---------------------------------------------------

  Future<Map<String, dynamic>?> _convertSelected(
    Map<String, dynamic>? envelope,
    Future<void> Function(Map<String, dynamic>) write,
  ) async {
    final original =
        envelope != null && GameHistory.gameData(envelope['data']) != null
        ? _withHistory(envelope)
        : envelope;
    if (envelope?['data'] case final Map data) {
      Map<String, dynamic> converted;
      try {
        converted = safelyConvertLegacySessionTrees(
          Map<String, dynamic>.from(data),
        );
      } catch (error, stack) {
        unawaited(AppDiagnostics.record('saved-tree-conversion', error, stack));
        rethrow;
      }
      if (!mapEquals(converted, data)) {
        final upgraded = {...original!, 'data': converted};
        await write(upgraded);
        return upgraded;
      }
    }
    return original;
  }

  Future<Map<String, dynamic>?> _loadActive() async {
    try {
      return await _convertSelected(await _readActive(), _writeActive);
    } on UnsupportedCastlingSetupException {
      final envelope = await _readActive();
      _validateRecoveryShape(envelope?['data']);
      _rememberActive(envelope);
      // Preserve the ordinary source through the existing Recent transition;
      // only unusable standalone Analysis/drill checkpoint progress is lost.
      await _archive(checkSetup: false);
      await _writeActive({
        'version': 1,
        'id': 'none',
        'data': null,
      }, checkSetup: false);
      throw const UnsupportedCastlingSetupException(recovered: true);
    } on SavedTreeConversionException catch (error) {
      final envelope = await _readActive();
      _validateRecoveryShape(envelope?['data']);
      _rememberActive(envelope);
      await _archive();
      await _writeActive({'version': 1, 'id': 'none', 'data': null});
      throw SavedTreeConversionException(error.cause, recovered: true);
    }
  }

  Future<bool> hasCheckpoint() =>
      _serial(() async => await _readActive() != null);

  Future<void> prepareHome() => _serial(() async {
    final envelope = await _readActive();
    if (envelope?['data'] case {'type': 'game' || 'review' || 'analysis'}) {
      await _startNew(checkSetup: false);
    }
  });

  Future<Map<String, dynamic>?> load() => _serial(() async {
    final envelope = await _loadActive();
    _rememberActive(envelope);
    return envelope?['data'] == null
        ? null
        : Map<String, dynamic>.from(_detach(envelope!['data']) as Map);
  });

  static Object? _detach(Object? value) => switch (value) {
    Map() => value.map((key, item) => MapEntry(key, _detach(item))),
    List() => value.map(_detach).toList(),
    _ => value,
  };

  Future<void> save(Map<String, Object?> data) => _save(data);

  Future<void> migrateLegacyCheckpoint(Map<String, dynamic> original) => _save(
    original,
    originalHistory: GameHistory.fromLegacy(original),
    checkSetup: false,
  );

  Future<void> _save(
    Map<String, Object?> data, {
    GameHistory? originalHistory,
    bool checkSetup = true,
  }) {
    final snapshot = Map<String, Object?>.from(_detach(data) as Map);
    return _serial(() async {
      final previous = await _convertSelected(await _current(), _writeActive);
      _rememberActive(previous);
      final now = DateTime.now();
      final id =
          _activeId ??
          '${now.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
      await _writeActive(
        _withHistory({
          if (previous?['id'] == id) ...previous!,
          'version': 1,
          'id': id,
          'updatedAt': now.toUtc().toIso8601String(),
          'data': snapshot,
          if (originalHistory != null) 'gameHistory': originalHistory.toJson(),
        }),
        checkSetup: checkSetup,
      );
    });
  }

  /// Preserve the source identity/date through a confirmed game continuation.
  Future<Future<void> Function()> preserveCheckpoint() async {
    final source = await _serial(() async {
      final envelope = await _readActive();
      return envelope == null
          ? null
          : Map<String, dynamic>.unmodifiable(envelope);
    });
    return () => _serial(() async {
      if ((await _current())?['id'] != source?['id']) await _archive();
      await _writeActive(source ?? {'version': 1, 'id': 'none', 'data': null});
    });
  }

  /// Explicit practice save: one saved-game row, ordinary checkpoint untouched.
  Future<void> saveDrill(String id, Map<String, Object?> data) {
    if (!RegExp(r'^drill-[0-9]+-[0-9]+$').hasMatch(id)) {
      throw const FormatException('Invalid drill attempt identifier');
    }
    final snapshot = {
      ...Map<String, Object?>.from(_detach(data) as Map),
      'drillAttemptId': id,
    };
    return _serial(() async {
      var destination = id;
      var previous = await _readRow(destination);
      // Reopening/continuing a saved drill in Recent games makes an ordinary
      // game. Never overwrite those later moves with its old practice copy.
      // Derive a stable fork so retrying after a failed save stays idempotent.
      for (
        var forks = 0;
        previous != null && (previous['data'] as Map?)?['drillAttemptId'] != id;
        forks++
      ) {
        if (forks == 16) {
          throw const FileSystemException('Could not preserve saved game');
        }
        final digest = crypto.sha256.convert(
          utf8.encode('$destination\n${jsonEncode(previous['data'])}'),
        );
        destination =
            'drill-${id.split('-')[1]}-${BigInt.parse('$digest', radix: 16)}';
        previous = await _readRow(destination);
      }
      // A drill id carries its start time, so it sorts among that day's games.
      final started = DateTime.fromMicrosecondsSinceEpoch(
        int.parse(id.split('-')[1]),
      );
      await _writeRow(
        _withHistory({
          'gameHistory': GameHistory.started(started).toJson(),
          ...?previous,
          'version': 1,
          'id': destination,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
          'data': snapshot,
        }),
      );
    });
  }

  static Map<String, dynamic>? _recentGameData(
    Object? value, {
    bool includeLive = true,
  }) {
    if (value is! Map) return null;
    final data = Map<String, dynamic>.from(value);
    if (data['type'] == 'review') {
      return _recentGameData(data['activeGame'], includeLive: includeLive);
    }
    if (data['type'] != 'game') return null;
    final state = data['recentState'];
    // Freeze the last saved clock when a live game becomes a manual recovery.
    if (state == 'active') {
      if (!includeLive) return null;
      return {...data, 'recentState': 'incomplete', 'clockPaused': true};
    }
    // Older saves have no recentState and derive their label from the PGN.
    if (state == null || state == 'incomplete' || state == 'completed') {
      return data;
    }
    return null;
  }

  Future<void> _archive({bool checkSetup = true}) async {
    final envelope = await _readActive();
    validateSessionSchema(envelope?['data'], checkSetup: checkSetup);
    final data = _recentGameData(envelope?['data']);
    if (!checkSetup &&
        GameHistory.gameData(envelope?['data']) != null &&
        data == null) {
      throw const FormatException('Saved game has an invalid archive state.');
    }
    if (envelope != null && data != null) {
      await _writeRow(
        _withHistory({...envelope, 'data': data}),
        checkSetup: false,
      );
    }
  }

  Future<void> startNew({DateTime? gameStartedAt}) =>
      _serial(() => _startNew(gameStartedAt: gameStartedAt));

  Future<void> _startNew({
    DateTime? gameStartedAt,
    bool checkSetup = true,
  }) async {
    await _archive(checkSetup: checkSetup);
    await _writeActive({
      'version': 1,
      'id': gameStartedAt == null
          ? _activeId ?? 'none'
          : '${gameStartedAt.microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}',
      'data': null,
      if (gameStartedAt != null)
        'gameHistory': GameHistory.started(gameStartedAt).toJson(),
    }, checkSetup: checkSetup);
    if (gameStartedAt == null) _activeId = null;
  }

  Future<void> discardActive({bool keepArchive = false}) => _serial(() async {
    final envelope = await _readActive();
    final id = envelope?['id'] as String? ?? _activeId ?? 'none';
    // Write the empty live game first so a process death can never restore
    // the discarded game as active.
    await _writeActive({'version': 1, 'id': id, 'data': null});
    _activeId = null;
    if (!keepArchive) await _deleteRows([id]);
  });

  Future<List<RecentSession>> recent() => _serial(() async {
    final rows = [
      for (final row in await (await _db).query(
        _table,
        columns: ['id', 'data'],
      ))
        (row['id'] as String, row['data'] as String),
    ];
    final (games, unreadable) = _inline
        ? _recentFrom(rows)
        : await _recentOffMain(rows);
    _noteUnreadable([for (final id in unreadable) 'game:$id']);
    final entries = {for (final game in games) game.id: game};
    if (_recentSession(await _readActive()) case final active?) {
      entries[active.id] = active;
    }
    return entries.values.toList()..sort((a, b) {
      final day = (b.history.playedOn ?? '').compareTo(
        a.history.playedOn ?? '',
      );
      if (day != 0) return day;
      final aStart = a.history.startedAt;
      final bStart = b.history.startedAt;
      if (aStart != null && bStart == null) return -1;
      if (aStart == null && bStart != null) return 1;
      final time = aStart == null ? 0 : bStart!.compareTo(aStart);
      return time != 0 ? time : b.id.compareTo(a.id);
    });
  });

  /// A row that can't be read is skipped and left in place, with the notice.
  static (List<RecentSession>, List<String>) _recentFrom(
    List<(String, String)> rows,
  ) {
    final games = <RecentSession>[];
    final unreadable = <String>[];
    for (final (id, source) in rows) {
      final envelope = _tryDecode(source).$1;
      if (envelope == null) unreadable.add(id);
      try {
        if (_recentSession(envelope) case final game?) games.add(game);
      } on FormatException {
        unreadable.add(id);
      } on UnsupportedSessionFormatException {
        unreadable.add(id);
      }
    }
    return (games, unreadable);
  }

  static RecentSession? _recentSession(Map<String, dynamic>? envelope) {
    if (envelope == null) return null;
    final data = _recentGameData(envelope['data'], includeLive: false);
    if (data == null) return null;
    final id = envelope['id'] as String;
    return RecentSession(
      id,
      DateTime.tryParse(envelope['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      data,
      history: envelope.containsKey('gameHistory')
          ? GameHistory.fromJson(envelope['gameHistory'])
          : GameHistory.fromLegacy(data),
    );
  }

  Future<Map<String, dynamic>?> open(String id) => _serial(() async {
    _checkId(id); // Validate the id before any writes.
    final active = await _readActive();
    final archived = await _readRow(id);
    final selected = active?['id'] == id ? active : archived;
    final imported = selected == null
        ? null
        : _recentGameData(selected['data']);
    if (imported?['importedPgn'] == true) {
      // Imported games are documents, not resumable Maia sessions. Validation
      // and Review opening must not rotate records or adjudicate their result.
      readSessionTree(imported!, imported['pgn'] as String?);
      return {
        ...Map<String, dynamic>.from(_detach(imported) as Map),
        'importedSessionId': id,
      };
    }
    final selectedActive =
        active?['id'] == id && _recentGameData(active?['data']) != null;
    final entry = selectedActive
        ? await _convertSelected(active, _writeActive)
        : await _convertSelected(archived, _writeRow);
    if (entry == null) return null;
    final data = _recentGameData(entry['data']);
    if (data == null) return null;
    // Refuse an unreadable selected tree before copying it into the active slot.
    // Repeated Recent attempts leave both the saved game and active game alone.
    readSessionTree(data, _sessionPgn(data) as String?);
    _rememberActive(selectedActive ? entry : active);
    await _archive();
    await _writeActive(_withHistory({...entry, 'data': data}));
    return Map<String, dynamic>.from(_detach(data) as Map);
  });

  /// Only an explicit completed annotation write updates an imported document.
  /// Opening, selecting positions, flipping and interactive evaluation are reads.
  Future<void> saveImportedAnnotations(String id, NativeTree tree) {
    final serializedTree = tree.toJson();
    final pgn = serializedTree['pgn'] as String;
    AnalysisSession.fromPgn(pgn);
    return _serial(() async {
      final entry = await _readRow(id);
      final data = entry == null ? null : _recentGameData(entry['data']);
      if (data?['importedPgn'] != true) return;
      final stored = switch (data!['tree']) {
        final Map tree => tree['pgn'],
        _ => NativeTree.fromPgn(data['pgn'] as String).export(),
      };
      if (stored == pgn) return;
      await _writeRow({
        ...entry!,
        'data': {
          ...data,
          'schema': 2,
          'tree': serializedTree,
          'importFingerprint':
              data['importFingerprint'] ??
              _pgnFingerprint(_savedGamePgn(data)!),
        },
      });
    });
  }

  /// Export must never call open(), which archives/replaces the active session.
  Future<String?> readPgnForExport(String id) => _serial(() async {
    _checkId(id);
    final active = await _readActive();
    final entry =
        active?['id'] == id && _recentGameData(active?['data']) != null
        ? active
        : await _readRow(id);
    if (entry == null || entry['id'] != id) return null;
    final originalData = _recentGameData(entry['data']);
    var data = originalData;
    var failedConversion = false;
    try {
      if (data != null) data = safelyConvertLegacySessionTrees(data);
    } on SavedTreeConversionException {
      failedConversion = true; // JSON-only tails are not part of portable PGN.
    }
    if (!failedConversion) return _savedGamePgn(data);
    final pgn = _sessionPgn(data);
    if (pgn is String) AnalysisSession.fromPgn(pgn);
    return pgn is String ? pgn : null;
  });

  Future<void> delete(String id) async => deleteMany([id]);

  Future<void> deleteMany(Iterable<String> ids) {
    final targets = ids.toSet();
    targets.forEach(_checkId);
    return _serial(() async {
      // Empty the live game first, so a process death can never restore a
      // deleted game as the active game on next launch.
      final activeId = (await _readActive())?['id'] as String?;
      if (activeId != null && targets.contains(activeId)) {
        await _writeActive({'version': 1, 'id': activeId, 'data': null});
        _activeId = null;
      }
      await _deleteRows(targets);
    });
  }
}

/// Saved drills get a small Endgame drills icon, like Lichess marks the kind
/// of game at the start of each history row.
Widget _recentGameTitle(
  BuildContext context,
  RecentSession game, {
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
  TextStyle? style,
}) {
  final title = game.localizedTitle(context);
  return Text.rich(
    TextSpan(
      children: [
        if (game.isDrill)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Icon(
                Icons.adjust,
                size: MediaQuery.textScalerOf(context).scale(14),
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                semanticLabel: l10n(context).endgameDrills,
              ),
            ),
          ),
        TextSpan(text: title),
      ],
    ),
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    style: style,
  );
}

class RecentGamesPage extends StatefulWidget {
  const RecentGamesPage({
    this.loadGames,
    this.openGame,
    this.deleteGames,
    this.readPgnForExport,
    super.key,
  });

  final Future<List<RecentSession>> Function()? loadGames;
  final Future<Map<String, dynamic>?> Function(String id)? openGame;
  final Future<void> Function(Iterable<String> ids)? deleteGames;
  final Future<String?> Function(String id)? readPgnForExport;

  @override
  State<RecentGamesPage> createState() => _RecentGamesPageState();
}

class _RecentGamesPageState extends State<RecentGamesPage> {
  List<RecentSession>? _games;
  Object? _loadError;
  bool _selecting = false;
  bool _busy = false;
  bool _updatingFiles = false;
  bool _exporting = false;
  bool _includePgnAnalysis = true;
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    try {
      final games =
          await (widget.loadGames?.call() ?? ActiveSessionStore.recent());
      if (!mounted) return;
      if (widget.loadGames == null) {
        await ActiveSessionStore.showUnreadableNotice(context);
      }
      if (!mounted) return;
      setState(() {
        _games = games;
        _loadError = null;
        _selected.removeWhere((id) => !games.any((game) => game.id == id));
        if (games.isEmpty) _selecting = false;
      });
    } catch (error, stackTrace) {
      unawaited(AppDiagnostics.record('recent-games-load', error, stackTrace));
      if (!mounted) return;
      setState(() => _loadError = error);
    }
  }

  void _toggleSelection(String id) {
    if (_busy) return;
    setState(() {
      _selecting = true;
      if (!_selected.add(id)) _selected.remove(id);
    });
  }

  void _cancelSelection() {
    if (_busy) return;
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  Future<void> _importGames() async {
    if (_busy) return;
    setState(() => _busy = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      await PgnFiles.open(context, destination: PgnDestination.recentGames);
      if (mounted) await _reload();
    } catch (error, stackTrace) {
      unawaited(
        AppDiagnostics.record('recent-games-import', error, stackTrace),
      );
      if (mounted) {
        _showOperationError(l10n(context).couldNotOpenPgn);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportSelected({required bool share}) async {
    if (_busy || _selected.isEmpty) return;
    // Selection order is irrelevant: use the exact displayed Recent Games order.
    final ids = [
      for (final game in _games ?? <RecentSession>[])
        if (_selected.contains(game.id)) game.id,
    ];
    if (ids.isEmpty) return;
    setState(() {
      _busy = true;
      _exporting = true;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      final pgn = await RecentGamesPgn.export(
        ids,
        widget.readPgnForExport ?? ActiveSessionStore.readPgnForExport,
        includeAnalysis: _includePgnAnalysis,
      );
      if (!mounted) return;
      await PgnFiles.export(
        context,
        pgn,
        share: share,
        failureMessage: l10n(context).recentExportFailed,
      );
    } catch (error, stackTrace) {
      unawaited(
        AppDiagnostics.record('recent-games-export', error, stackTrace),
      );
      if (mounted) {
        _showOperationError(switch (error) {
          PgnExportGameTooLarge() => l10n(context).recentExportGameTooLarge,
          PgnExportTooLarge() => l10n(context).recentExportTooLarge,
          _ => l10n(context).recentExportFailed,
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _exporting = false;
        });
      }
    }
  }

  Future<void> _deleteGames(List<RecentSession> games) async {
    if (_busy || games.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _confirmAndDeleteGames(games);
    } catch (error, stackTrace) {
      unawaited(
        AppDiagnostics.record('recent-games-delete', error, stackTrace),
      );
      if (mounted) {
        _showOperationError(l10n(context).recentDeleteFailed);
        // A batch can fail after deleting some entries. Refresh the list so a
        // retry targets the records that actually remain.
        await _reload();
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _updatingFiles = false;
        });
      }
    }
  }

  void _showOperationError(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openGame(RecentSession game) async {
    // Guard synchronously as another tap may arrive before the busy frame.
    if (_busy) return;
    setState(() {
      _busy = true;
      _updatingFiles = true;
    });
    var opened = false;
    try {
      final data =
          await (widget.openGame?.call(game.id) ??
              ActiveSessionStore.open(game.id));
      if (!mounted) return;
      if (data == null) {
        _showOperationError(l10n(context).recentOpenFailed);
      } else {
        Navigator.pop(context, data);
        opened = true;
      }
    } catch (error, stackTrace) {
      unawaited(AppDiagnostics.record('recent-games-open', error, stackTrace));
      if (mounted) {
        _showOperationError(l10n(context).recentOpenFailed);
      }
    } finally {
      // Keep rejecting callbacks while a successfully opened page exits.
      if (mounted && !opened) {
        setState(() {
          _busy = false;
          _updatingFiles = false;
        });
      }
    }
  }

  Future<void> _confirmAndDeleteGames(List<RecentSession> games) async {
    final count = games.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n(context).recentDeleteTitle(count)),
        content: Text(l10n(context).recentDeleteWarning(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n(context).deleteAction),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _updatingFiles = true);
    final ids = games.map((game) => game.id);
    if (widget.deleteGames case final deleteGames?) {
      await deleteGames(ids);
    } else {
      await ActiveSessionStore.deleteMany(ids);
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selecting = false;
      _games = null;
    });
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final games = _games;
    final page = Scaffold(
      appBar: AppBar(
        bottom: _updatingFiles || _exporting
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  semanticsLabel: _exporting
                      ? l10n(context).recentExportGames
                      : l10n(context).recentUpdating,
                ),
              )
            : null,
        leading: _selecting
            ? IconButton(
                tooltip: l10n(context).cancel,
                onPressed: _cancelSelection,
                icon: const Icon(Icons.close),
              )
            : null,
        title: Text(
          _selecting
              ? l10n(context).recentSelectedCount(_selected.length)
              : l10n(context).recentGames,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_selecting && games != null) ...[
            PopupMenuButton<bool>(
              key: const ValueKey('export-selected-games'),
              tooltip: l10n(context).recentExportGames,
              enabled: _selected.isNotEmpty && !_busy,
              icon: const Icon(Icons.ios_share_outlined),
              onSelected: (share) => unawaited(_exportSelected(share: share)),
              itemBuilder: (_) => [
                PgnAnalysisExportOption<bool>(
                  initialValue: _includePgnAnalysis,
                  onChanged: (value) => _includePgnAnalysis = value,
                ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: false,
                  child: Text(l10n(context).savePgnFile),
                ),
                PopupMenuItem(value: true, child: Text(l10n(context).sharePgn)),
              ],
            ),
            IconButton(
              key: const ValueKey('select-all-games'),
              tooltip: _selected.length == games.length
                  ? l10n(context).recentClearSelection
                  : l10n(context).recentSelectAll,
              onPressed: () {
                if (_busy) return;
                setState(() {
                  if (_selected.length == games.length) {
                    _selected.clear();
                  } else {
                    _selected.addAll(games.map((game) => game.id));
                  }
                });
              },
              icon: const Icon(Icons.select_all),
            ),
            IconButton(
              key: const ValueKey('delete-selected-games'),
              tooltip: l10n(context).deleteAction,
              onPressed: _selected.isEmpty
                  ? null
                  : () => _deleteGames(
                      games
                          .where((game) => _selected.contains(game.id))
                          .toList(),
                    ),
              icon: const Icon(Icons.delete_outline),
            ),
          ] else
            PopupMenuButton<String>(
              key: const ValueKey('recent-games-menu'),
              enabled: !_busy,
              onSelected: (action) {
                if (_busy) return;
                if (action == 'import') unawaited(_importGames());
                if (action == 'select') setState(() => _selecting = true);
                if (action == 'delete-all' && games != null) {
                  unawaited(_deleteGames(games));
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'import',
                  child: Text(l10n(context).importPgn),
                ),
                if (games != null && games.isNotEmpty) ...[
                  PopupMenuItem(
                    value: 'select',
                    child: Text(l10n(context).recentSelectGames),
                  ),
                  PopupMenuItem(
                    value: 'delete-all',
                    child: Text(l10n(context).recentDeleteAll),
                  ),
                ],
              ],
            ),
        ],
      ),
      body: Builder(
        builder: (context) {
          if (_loadError != null) {
            return Center(child: Text(l10n(context).recentLoadFailed));
          }
          if (games == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (games.isEmpty) {
            return Center(
              child: Text(
                l10n(context).recentEmpty,
                textAlign: TextAlign.center,
              ),
            );
          }
          return LayoutBuilder(
            builder: (context, constraints) {
              final strings = l10n(context);
              final theme = Theme.of(context).textTheme;
              final dateStyle = theme.bodySmall!.copyWith(
                fontFeatures: const [ui.FontFeature.tabularFigures()],
              );
              final resultStyle = theme.bodyMedium!;
              double textWidth(String text, TextStyle style) {
                final painter = TextPainter(
                  text: TextSpan(text: text, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout();
                final width = painter.width.ceilToDouble() + 2;
                painter.dispose();
                return width;
              }

              final dateWidth = [
                textWidth(strings.recentDateColumn, theme.labelMedium!),
                textWidth('8888/88/88', dateStyle),
                if (games.any((game) => game.history.playedDate == null))
                  textWidth(strings.dateUnknown, dateStyle),
              ].reduce(max);
              final resultWidth = [
                textWidth(strings.recentResultColumn, theme.labelMedium!),
                for (final label in {
                  strings.recentIncomplete,
                  strings.recentCompleted,
                  '1/2-1/2',
                })
                  textWidth(label, resultStyle),
              ].reduce(max);
              final minimumGameWidth = MediaQuery.textScalerOf(context)
                  .scale(96);
              if (min(constraints.maxWidth, 1100) <
                  dateWidth +
                      resultWidth +
                      minimumGameWidth +
                      56 +
                      (_selecting ? 48 : 0)) {
                return ListView.builder(
                  key: const PageStorageKey('recent-games-list'),
                  itemCount: games.length,
                  itemBuilder: (context, index) {
                    final game = games[index];
                    final date = game.history.playedDate;
                    return ListTile(
                      key: ValueKey('recent-game-${game.id}'),
                      selected: _selected.contains(game.id),
                      leading: _selecting
                          ? Checkbox(
                              value: _selected.contains(game.id),
                              onChanged: (_) => _toggleSelection(game.id),
                            )
                          : null,
                      title: _recentGameTitle(context, game),
                      subtitle: _recentResultSubtitle(
                        context,
                        game,
                        _recentGameDate(context, date),
                      ),
                      onTap: () {
                        if (_busy) return;
                        if (_selecting) {
                          _toggleSelection(game.id);
                          return;
                        }
                        unawaited(_openGame(game));
                      },
                      onLongPress: () => _toggleSelection(game.id),
                    );
                  },
                );
              }
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(
                    children: [
                      Padding(
                        key: const ValueKey('recent-table-header'),
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          12,
                          8,
                          12,
                          8,
                        ),
                        child: DefaultTextStyle(
                          style: Theme.of(context).textTheme.labelMedium!,
                          child: Row(
                            children: [
                              if (_selecting) const SizedBox(width: 48),
                              SizedBox(
                                width: dateWidth,
                                child: Semantics(
                                  header: true,
                                  child: Text(strings.recentDateColumn),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    strings.recentGameColumn,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              SizedBox(
                                width: resultWidth,
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    strings.recentResultColumn,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView.builder(
                          key: const PageStorageKey('recent-games-list'),
                          itemCount: games.length,
                          itemBuilder: (context, index) {
                            final game = games[index];
                            final played = game.history.playedDate;
                            final date = _recentGameDate(context, played);
                            final result = game.localizedResult(context);
                            final description = switch (game.outcome) {
                              RecentGameOutcome.win => strings.recentWinResult(
                                result,
                              ),
                              RecentGameOutcome.loss =>
                                strings.recentLossResult(result),
                              RecentGameOutcome.draw =>
                                strings.recentDrawResult(result),
                              _ => result,
                            };
                            return Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ListTile(
                                  key: ValueKey('recent-game-${game.id}'),
                                  minTileHeight: 52,
                                  minVerticalPadding: 4,
                                  horizontalTitleGap: 16,
                                  contentPadding:
                                      const EdgeInsetsDirectional.symmetric(
                                        horizontal: 12,
                                      ),
                                  selected: _selected.contains(game.id),
                                  leading: SizedBox(
                                    width: dateWidth + (_selecting ? 48 : 0),
                                    child: Row(
                                      children: [
                                        if (_selecting)
                                          SizedBox(
                                            width: 48,
                                            child: Checkbox(
                                              value: _selected.contains(
                                                game.id,
                                              ),
                                              onChanged: (_) =>
                                                  _toggleSelection(game.id),
                                            ),
                                          ),
                                        Expanded(
                                          child: Text(
                                            date,
                                            maxLines: 1,
                                            softWrap: false,
                                            style: dateStyle,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: _recentGameTitle(
                                          context,
                                          game,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      SizedBox(
                                        width: resultWidth,
                                        child: Text(
                                          result,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          softWrap: false,
                                          semanticsLabel: description,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: _recentResultColor(
                                                  context,
                                                  game,
                                                ),
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: () {
                                    if (_busy) return;
                                    if (_selecting) {
                                      _toggleSelection(game.id);
                                    } else {
                                      unawaited(_openGame(game));
                                    }
                                  },
                                  onLongPress: () => _toggleSelection(game.id),
                                ),
                                const Divider(height: 1),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
    return PopScope(
      canPop: !_busy && !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _cancelSelection();
      },
      child: AbsorbPointer(absorbing: _busy, child: page),
    );
  }
}
