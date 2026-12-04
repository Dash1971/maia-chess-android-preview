import 'dart:convert';

import 'package:dartchess/dartchess.dart';

const maxPgnBytes = 5 * 1024 * 1024;
const maxPgnNodes = 20000;
const maxPgnDepth = 64;
const maxPgnPlies = 2000;
typedef PgnReadGame = ({
  String raw,
  int endOffset,
  PgnGame<PgnNodeData> game,
  bool lossless,
});
typedef _RawGame = ({
  PgnLazyGame lazy,
  int end,
  int depth,
  String? result,
  bool lossless,
});

/// Native lazy headers and public parsing; no private movetext parser copy.
void visitPgnGames(
  String source, {
  required void Function(PgnReadGame) onGame,
  bool parseMoves = true,
  void Function(int offset)? onProgress,
}) {
  for (final raw in _rawGames(source)) {
    onGame(_read(raw, parseMoves: parseMoves));
    onProgress?.call(raw.end);
  }
  onProgress?.call(source.length);
}

PgnReadGame readPgnGame(String source) {
  final records = _rawGames(source);
  if (records.isEmpty) throw const FormatException('The PGN contains no game.');
  if (records.length != 1) {
    throw const FormatException('More than one game in a saved game record.');
  }
  return _read(records.single, parseMoves: true);
}

PgnReadGame _read(_RawGame record, {required bool parseMoves}) {
  if (parseMoves && record.depth > maxPgnDepth) {
    throw const FormatException('PGN variations are too deeply nested.');
  }
  final game = parseMoves
      ? PgnGame.parsePgn(
          _newlines(record.lazy.rawPgn),
          initHeaders: PgnGame.emptyHeaders,
        )
      : PgnGame<PgnNodeData>(
          headers: Map.of(record.lazy.headers),
          moves: PgnNode(),
          comments: [],
        );
  if (record.result == '1/2-1/2') game.headers['Result'] = '1/2-1/2';
  if (parseMoves) {
    // Bound native AST/position work independently of lenient PGN grammar.
    var count = 0;
    final pending = <PgnNode<PgnNodeData>>[game.moves];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      count += node.children.length;
      if (count > maxPgnNodes) {
        throw const FormatException('PGN has too many moves.');
      }
      pending.addAll(node.children);
    }
  }
  final declared = record.lazy.headers['Result'];
  return (
    raw: record.lazy.rawPgn,
    endOffset: record.end,
    game: game,
    // Preserve source-only notes/tags in duplicate identity, not a second lexer.
    lossless:
        record.lossless &&
        (declared == null || declared == game.headers['Result']) &&
        (game.headers.isNotEmpty ||
            game.moves.children.isNotEmpty ||
            game.comments.isNotEmpty ||
            record.lazy.rawPgn == record.result),
  );
}

String _newlines(String source) =>
    source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

final _tag = RegExp(r'\[([A-Za-z0-9_+#=:-]+)\s+"(?:[^"\\\r\n]|\\.)*"\]');
final _result = RegExp(r'(?:1/2-1/2|1-0|0-1|\*)(?=$|[\s{}();\[])');
final _nextRecord = RegExp(r'[^\s{}();$!?]');
final _nag = RegExp(r'\$\d+');
final _newline = RegExp(r'[\r\n]');

/// Temporary record-boundary repair for dartchess 0.15.0's lazy splitter and
/// draw-result token. SAN, NAGs, comments and all move nodes remain native.
/// Remove when the public API passes the recorded framing/result regressions.
List<_RawGame> _rawGames(String source) {
  if (source.length > maxPgnBytes || utf8.encode(source).length > maxPgnBytes) {
    throw const FormatException('PGN is too large.');
  }
  final native = PgnGame.parseMultiGameLazy(
    source,
    initHeaders: PgnGame.emptyHeaders,
  );
  final byRaw = {for (final game in native) game.rawPgn.trim(): game};
  final boundaries = <int>{};
  var cursor = 0;
  for (final game in native) {
    final start = source.indexOf(game.rawPgn, cursor);
    if (start > 0) boundaries.add(start);
    cursor = start + game.rawPgn.length;
  }
  final records = <_RawGame>[];
  var start = 0, depth = 0, maxDepth = 0;
  var brace = false, lossless = true;
  String? result;
  final tags = <String>{};
  void emit(int end) {
    final raw = source.substring(start, end).trim();
    if (raw.isNotEmpty) {
      final lazy =
          byRaw[raw] ??
          PgnGame.parseMultiGameLazy(
            _newlines(raw),
            initHeaders: PgnGame.emptyHeaders,
          ).firstOrNull;
      if (lazy != null) {
        records.add((
          lazy: PgnLazyGame(headers: lazy.headers, rawPgn: raw),
          end: end,
          depth: maxDepth,
          result: result,
          lossless: lossless,
        ));
      }
    }
    start = end;
    depth = maxDepth = 0;
    result = null;
    lossless = true;
    tags.clear();
  }

  for (var i = 0; i < source.length;) {
    final c = source.codeUnitAt(i);
    if (brace) {
      if (c == 125) brace = false;
      i++;
      continue;
    }
    if (c == 59 ||
        (c == 37 &&
            (i == 0 || source[i - 1] == '\n' || source[i - 1] == '\r'))) {
      lossless = false; // Native serialization discards line/escape comments.
      i = source.indexOf(_newline, i);
      if (i < 0) break;
      i++;
      continue;
    }
    if (c == 123) {
      brace = true;
      i++;
      continue;
    }
    if (result != null && c == 36) {
      i = _nag.matchAsPrefix(source, i)?.end ?? i + 1;
      continue;
    }
    final tag = c == 91 ? _tag.matchAsPrefix(source, i) : null;
    if (depth == 0 &&
        (boundaries.contains(i) ||
            (result != null && _nextRecord.matchAsPrefix(source, i) != null))) {
      emit(i);
    }
    if (tag != null) {
      if (!tags.add(tag[1]!)) lossless = false;
      i = tag.end;
      continue;
    }
    if (c == 40) {
      depth++;
      if (depth > maxDepth) maxDepth = depth;
    } else if (c == 41 && depth > 0) {
      depth--;
    } else if (depth == 0) {
      final ending = _result.matchAsPrefix(source, i);
      if (ending != null) {
        result = ending[0];
        i = ending.end;
        continue;
      }
    }
    i++;
  }
  emit(source.length);
  return records;
}
