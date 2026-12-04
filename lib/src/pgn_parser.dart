import 'dart:convert';

import 'package:dartchess/dartchess.dart';

const maxPgnBytes = 5 * 1024 * 1024;
const maxPgnNodes = 20000;
const maxPgnPlies = 2000;
const maxPgnDepth = 64;
// A per-position annotation run is bounded before native comment accumulation.
// This rejects floods without deleting or truncating any imported annotation.
const maxConsecutivePgnAnnotations = 256;

class PgnPlyLimitException extends FormatException {
  const PgnPlyLimitException()
    : super('PGN has too many moves (maximum 2,000 plies per line).');
}

class PgnAnnotationLimitException extends FormatException {
  const PgnAnnotationLimitException()
    : super('PGN has too many consecutive annotations.');
}

typedef PgnReadGame = ({
  String raw,
  int endOffset,
  PgnGame<PgnNodeData> game,
  bool lossless,
  bool hasContent,
});
typedef _RawGame = ({
  PgnLazyGame lazy,
  String parseSource,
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
  // Headerless records need native SAN recognition to distinguish a game from
  // a footer/result-only file. This does not replay or validate legal moves.
  final parsed = parseMoves || record.lazy.headers.isEmpty
      ? PgnGame.parsePgn(
          _newlines(record.parseSource),
          initHeaders: PgnGame.emptyHeaders,
        )
      : null;
  final hasContent =
      record.lazy.headers.isNotEmpty || parsed!.moves.children.isNotEmpty;
  final game = parseMoves
      ? parsed!
      : PgnGame<PgnNodeData>(
          headers: Map.of(record.lazy.headers),
          moves: PgnNode(),
          comments: [],
        );
  if (record.result != null &&
      (record.result == '1/2-1/2' ||
          !record.lazy.headers.containsKey('Result'))) {
    game.headers['Result'] = record.result!;
  }
  if (parsed != null) {
    // Bound native AST/position work independently of lenient PGN grammar.
    var count = 0;
    final pending = <(PgnNode<PgnNodeData>, int)>[(parsed.moves, 0)];
    while (pending.isNotEmpty) {
      final (node, ply) = pending.removeLast();
      if (ply > maxPgnPlies) throw const PgnPlyLimitException();
      count += node.children.length;
      if (count > maxPgnNodes) {
        throw const FormatException('PGN has too many moves.');
      }
      pending.addAll(node.children.map((child) => (child, ply + 1)));
    }
  }
  final declared = record.lazy.headers['Result'];
  return (
    raw: record.lazy.rawPgn,
    endOffset: record.end,
    game: game,
    hasContent: hasContent,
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
  if (source.contains('\u0000')) {
    throw const FormatException('PGN contains binary data.');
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
  var annotationRun = 0;
  var movetext = false;
  int? headerStart;
  var headerEnd = 0;
  int? leadingComment;
  var resultEnd = 0;
  String? result;
  final tags = <String>{};
  void emit(int end) {
    final raw = source.substring(start, end).trim();
    if (raw.isNotEmpty) {
      // Native headers must precede root comments. Keep source bytes for export
      // identity, but present an introductory comment after its own tag block.
      final parseSource =
          headerStart != null &&
              source.substring(start, headerStart!).trim().isNotEmpty
          ? '${source.substring(headerStart!, headerEnd)}\n${source.substring(start, headerStart!)}${source.substring(headerEnd, end)}'
          : raw;
      final lazy =
          (parseSource == raw ? byRaw[raw] : null) ??
          PgnGame.parseMultiGameLazy(
            _newlines(parseSource),
            initHeaders: PgnGame.emptyHeaders,
          ).firstOrNull;
      if (lazy != null) {
        records.add((
          lazy: PgnLazyGame(headers: lazy.headers, rawPgn: raw),
          parseSource: parseSource,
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
    resultEnd = 0;
    leadingComment = null;
    annotationRun = 0;
    movetext = false;
    headerStart = null;
    headerEnd = 0;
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
      if (++annotationRun > maxConsecutivePgnAnnotations) {
        throw const PgnAnnotationLimitException();
      }
      if (result != null &&
          leadingComment == null &&
          source.substring(resultEnd, i).contains(_newline)) {
        leadingComment = i;
      }
      brace = true;
      i++;
      continue;
    }
    if (c == 36) {
      if (++annotationRun > maxConsecutivePgnAnnotations) {
        throw const PgnAnnotationLimitException();
      }
      i = _nag.matchAsPrefix(source, i)?.end ?? i + 1;
      continue;
    }
    final tag = c == 91 ? _tag.matchAsPrefix(source, i) : null;
    if ((tag?[1] == 'Event' && movetext) ||
        (depth == 0 &&
            (boundaries.contains(i) ||
                (result != null &&
                    _nextRecord.matchAsPrefix(source, i) != null)))) {
      emit(leadingComment ?? i);
    }
    if (tag != null) {
      if (!movetext) {
        headerStart ??= i;
        headerEnd = tag.end;
      }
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
        resultEnd = ending.end;
        i = ending.end;
        continue;
      }
    }
    if (c > 32 && c != 40 && c != 41 && c != 125) {
      annotationRun = 0;
      movetext = true;
    }
    i++;
  }
  emit(source.length);
  return records;
}
