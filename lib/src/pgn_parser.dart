import 'dart:convert';

import 'package:dartchess/dartchess.dart';

const maxPgnBytes = 5 * 1024 * 1024;
const maxPgnNodes = 20000;
const maxPgnPlies = 2000;
const maxPgnDepth = 64;
const maxPgnAnnotations = maxPgnNodes;
// Native 0.15.0 repeatedly slices the remaining line around brace comments.
// Bound that work even when ignored text separates annotations.
const maxPgnCommentCopyWork = 128 * 1024 * 1024;

class PgnPlyLimitException extends FormatException {
  const PgnPlyLimitException()
    : super('PGN has too many moves (maximum 2,000 plies per line).');
}

class PgnAnnotationLimitException extends FormatException {
  const PgnAnnotationLimitException()
    : super('PGN annotations exceed the safe parsing limit.');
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
  bool importing = false,
  void Function(int offset)? onProgress,
}) {
  for (final raw in _rawGames(source, importing: importing)) {
    onGame(_read(raw, parseMoves: parseMoves, importing: importing));
    onProgress?.call(raw.end);
  }
  onProgress?.call(source.length);
}

/// Check the same framing work budget on canonical exports without replaying
/// moves or allocating another AST. Serialization can flatten source lines.
void validatePgnWork(String source) {
  _rawGames(source, importing: true);
}

PgnReadGame readPgnGame(String source, {bool importing = false}) {
  final records = _rawGames(source, importing: importing);
  if (records.isEmpty) throw const FormatException('The PGN contains no game.');
  if (records.length != 1) {
    throw const FormatException('More than one game in a saved game record.');
  }
  return _read(records.single, parseMoves: true, importing: importing);
}

PgnReadGame _read(
  _RawGame record, {
  required bool parseMoves,
  required bool importing,
}) {
  if (parseMoves && record.depth > maxPgnDepth) {
    throw const FormatException('PGN variations are too deeply nested.');
  }
  // New headerless imports need native SAN recognition to distinguish a game from
  // a footer/result-only file. This does not replay or validate legal moves.
  final parsed = parseMoves || (importing && record.lazy.headers.isEmpty)
      ? PgnGame.parsePgn(
          _newlines(record.parseSource),
          initHeaders: PgnGame.emptyHeaders,
        )
      : null;
  var hasRealMove = false;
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
    var count = 0, longestLine = 0;
    final pending = <(PgnNode<PgnNodeData>, int)>[(parsed.moves, 0)];
    while (pending.isNotEmpty) {
      final (node, ply) = pending.removeLast();
      hasRealMove |= node.children.any((child) => child.data.san != '--');
      if (!parseMoves && hasRealMove) {
        break; // Only classify lazy headerless input.
      }
      if (ply > longestLine) {
        longestLine = ply;
      }
      count += node.children.length;
      if (parseMoves) {
        if (importing && longestLine > maxPgnPlies) {
          throw const PgnPlyLimitException();
        }
        if (count > maxPgnNodes) {
          throw const FormatException('PGN has too many moves.');
        }
      }
      pending.addAll(node.children.map((child) => (child, ply + 1)));
    }
  }
  final declared = record.lazy.headers['Result'];
  return (
    raw: record.lazy.rawPgn,
    endOffset: record.end,
    game: game,
    hasContent: record.lazy.headers.isNotEmpty || hasRealMove,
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
final _nag = RegExp(r'\$\d+|[!?]{1,2}');
final _newline = RegExp(r'[\r\n]');

/// Temporary record-boundary repair for dartchess 0.15.0's lazy splitter and
/// draw-result token. SAN, NAGs, comments and all move nodes remain native.
/// Remove when the public API passes the recorded framing/result regressions.
List<_RawGame> _rawGames(String source, {bool importing = false}) {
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
  // Import work is bounded across the entire collection, not just each record.
  var annotationCount = 0, commentCopyWork = 0;
  var commentLineEnd = -1;
  var movetext = false;
  int? headerStart;
  var headerEnd = 0;
  int? leadingComment;
  // Reuse the first newline across same-line results; never rescan a suffix.
  var resultNewline = -1;
  String? result;
  final tags = <String>{};
  void annotation() {
    if (importing && ++annotationCount > maxPgnAnnotations) {
      throw const PgnAnnotationLimitException();
    }
  }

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
    leadingComment = null;
    movetext = false;
    headerStart = null;
    headerEnd = 0;
    lossless = true;
    tags.clear();
  }

  for (var i = 0; i < source.length;) {
    final c = source.codeUnitAt(i);
    if (brace) {
      i = source.indexOf('}', i);
      if (i < 0) break;
      brace = false;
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
      annotation();
      if (importing) {
        if (commentLineEnd < i) {
          commentLineEnd = source.indexOf(_newline, i);
          if (commentLineEnd < 0) {
            commentLineEnd = source.length;
          }
        }
        if ((commentCopyWork += 2 * (commentLineEnd - i)) >
            maxPgnCommentCopyWork) {
          throw const PgnAnnotationLimitException();
        }
      }
      if (result != null && leadingComment == null && resultNewline < i) {
        leadingComment = i;
      }
      brace = true;
      i++;
      continue;
    }
    if (c == 36 || c == 33 || c == 63) {
      annotation();
      i = _nag.matchAsPrefix(source, i)?.end ?? i + 1;
      continue;
    }
    final tag = c == 91 ? _tag.matchAsPrefix(source, i) : null;
    if ((tag?[1] == 'Event' && movetext && (importing || depth == 0)) ||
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
        if (resultNewline < ending.end) {
          final newline = source.indexOf(_newline, ending.end);
          resultNewline = newline < 0 ? source.length : newline;
        }
        i = ending.end;
        continue;
      }
    }
    if (c > 32 && c != 40 && c != 41 && c != 125) {
      movetext = true;
    }
    i++;
  }
  emit(source.length);
  return records;
}
