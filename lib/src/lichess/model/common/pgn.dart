// Adapted from lichess-org/dartchess v0.15.0 (a95e0bc430e81e352bd368eb105838278f313515).
// GPL-3.0; source hashes, scoped diagnostics/framing changes and notices: ../../UPSTREAM.md.
import 'dart:convert';

import 'package:dartchess/dartchess.dart';

const maxPgnBytes = 5 * 1024 * 1024;
typedef PgnReadGame = ({String raw, int endOffset, PgnGame<PgnNodeData> game, bool lossless});

/// One native lexer for strict imports/exports and lazy chooser framing.
void visitPgnGames(
  String source, {
  required void Function(PgnReadGame) onGame,
  bool parseMoves = true,
  bool strict = true,
  void Function(int offset)? onProgress,
}) {
  if (source.length > maxPgnBytes || utf8.encode(source).length > maxPgnBytes) {
    throw const FormatException('PGN is too large.');
  }
  _PgnParser(
    (game, start, end, lossless) => onGame((
      game: game,
      raw: source.substring(start, end).trim(),
      endOffset: end,
      lossless: lossless,
    )),
    PgnGame.emptyHeaders,
    parseMoves: parseMoves,
    strict: strict,
    onProgress: onProgress,
  ).parse(source);
}

PgnReadGame readPgnGame(String source) {
  PgnReadGame? result;
  visitPgnGames(
    source,
    onGame: (game) {
      if (result != null) {
        throw const FormatException('More than one game in a saved game record.');
      }
      result = game;
    },
  );
  return result ?? (throw const FormatException('The PGN contains no game.'));
}

/// A frame used for parsing a line
class _ParserFrame {
  PgnNode<PgnNodeData> parent;
  bool root;
  PgnChildNode<PgnNodeData>? node;
  List<String>? startingComments;

  _ParserFrame({required this.parent, required this.root});
}

enum _ParserState { bom, pre, headers, moves, comment }

const _bom = '\ufeff';

bool _isWhitespace(String line) => RegExp(r'^\s*$').hasMatch(line);

bool _isCommentLine(String line) =>
    line.trimLeft().startsWith('%'); // Maia: retained escape-line tolerance.

final _headerReg = RegExp(r'^\s*\[([A-Za-z0-9][A-Za-z0-9_+#=:-]*)\s+"((?:[^"\\]|\\"|\\\\)*)"\]');

final _headerAtReg = RegExp(_headerReg.pattern.substring(1));

/// A class to read a string and create a [PgnGame]
class _PgnParser {
  final bool parseMoves;
  final bool strict;
  final void Function(int)? onProgress;
  int _start = 0, _lineOffset = 0, _nodes = 0, _lazyDepth = 0;
  int get _depth => parseMoves ? _stack.length - 1 : _lazyDepth;
  bool _ended = false, _seenMove = false, _sawResult = false, _lossless = true;
  final _reports = Stopwatch()..start();
  late bool _found;
  late _ParserState _state = _ParserState.pre;
  late PgnHeaders _gameHeaders;
  late List<String> _gameComments;
  late PgnNode<PgnNodeData> _gameMoves;
  late List<_ParserFrame> _stack;
  late List<String> _commentBuf;

  /// Function to which the parsed game is passed to
  final void Function(PgnGame<PgnNodeData>, int start, int end, bool lossless) emitGame;

  /// Function to create the headers
  final PgnHeaders Function() initHeaders;

  _PgnParser(
    this.emitGame,
    this.initHeaders, {
    this.parseMoves = true,
    this.strict = true,
    this.onProgress,
  }) {
    _resetGame();
    _state = _ParserState.bom;
  }

  void _resetGame() {
    _found = false;
    _ended = _seenMove = _sawResult = false;
    _lossless = true;
    _nodes = _lazyDepth = 0;
    _state = _ParserState.pre;
    _gameHeaders = initHeaders();
    _gameMoves = PgnNode();
    _gameComments = [];
    _commentBuf = [];
    _stack = [_ParserFrame(parent: _gameMoves, root: true)];
  }

  void _emit(int end) {
    if (strict && _state == _ParserState.comment) {
      throw const FormatException('Malformed PGN comment.');
    }
    if (strict && _depth != 0) {
      throw const FormatException('Malformed PGN variation.');
    }
    if (_state == _ParserState.comment) _handleComment();
    if (_found) {
      if (strict && _gameHeaders.isEmpty && !_seenMove && !_sawResult) {
        throw const FormatException('The PGN contains no game.');
      }
      emitGame(
        PgnGame(headers: _gameHeaders, moves: _gameMoves, comments: _gameComments),
        _start,
        end,
        _lossless,
      );
    }
    _resetGame();
    _start = end;
  }

  bool _escapeLine(String line) {
    if (!_isCommentLine(line)) return false;
    _lossless = false;
    return true;
  }

  void _gap(String text) {
    if (!strict) return;
    if (text.contains('}')) {
      throw const FormatException('Malformed PGN comment.');
    }
    if (!RegExp(r'^(?:\s|\d+\.(?:\.\.)?)*$').hasMatch(text)) {
      throw const FormatException('The PGN contains invalid movetext.');
    }
  }

  /// Native line/state traversal, with source spans and bounded progress.
  void parse(String data) {
    var idx = 0;
    for (final ending in RegExp(r'\r\n|[\r\n]').allMatches(data)) {
      _lineOffset = idx;
      _handleLine(data.substring(idx, ending.start));
      idx = ending.end;
      if (_reports.elapsedMilliseconds >= 40) {
        onProgress?.call(idx);
        _reports.reset();
      }
    }
    _lineOffset = idx;
    _handleLine(data.substring(idx));
    _emit(data.length);
    onProgress?.call(data.length);
  }

  void _handleLine(String line) {
    var freshLine = true;
    var lineBase = _lineOffset;
    continuedLine:
    for (;;) {
      switch (_state) {
        case _ParserState.bom:
          {
            if (line.startsWith(_bom)) {
              line = line.substring(_bom.length);
              lineBase += _bom.length;
            }
            _state = _ParserState.pre;
            continue;
          }

        case _ParserState.pre:
          {
            if (_isWhitespace(line) || _escapeLine(line)) return;
            _found = true;
            _state = _ParserState.headers;
            continue;
          }

        case _ParserState.headers:
          {
            if (_escapeLine(line)) return;
            var moreHeaders = true;
            final headerReg = _headerReg;
            while (moreHeaders) {
              moreHeaders = false;
              final before = line.length;
              line = line.replaceFirstMapped(headerReg, (match) {
                if (match[1] != null && match[2] != null) {
                  if (_gameHeaders.containsKey(match[1]!)) _lossless = false;
                  _gameHeaders[match[1]!] = match[2]!
                      .replaceAll('\\"', '"')
                      .replaceAll('\\\\', '\\');
                  moreHeaders = true;
                  freshLine = false;
                }
                return '';
              });
              lineBase += before - line.length;
            }
            if (_isWhitespace(line)) return;
            _state = _ParserState.moves;
            continue;
          }

        case _ParserState.moves:
          {
            if (freshLine) {
              if (_isWhitespace(line) || _escapeLine(line)) return;
            }
            final tokenRegex = RegExp(
              r'(?:[NBKRQ]?[a-h]?[1-8]?[-x]?[a-h][1-8](?:=?[nbrqkNBRQK])?|[pnbrqkPNBRQK]?@[a-h][1-8]|O-O-O|0-0-0|O-O|0-0)[+#]?|--|Z0|0000|@@@@|{|;|\$\d{1,4}|[?!]{1,2}|\(|\)|\*|1-0|0-1|1\/2-1\/2',
            );
            final matches = tokenRegex.allMatches(line).iterator;
            var cursor = 0;
            for (;;) {
              final match = matches.moveNext() ? matches.current : null;
              final header = _headerAtReg.matchAsPrefix(line, cursor);
              if (_depth == 0 && header != null) {
                if (_seenMove || _ended) _emit(lineBase + cursor);
                _found = true;
                _state = _ParserState.headers;
                line = line.substring(cursor);
                lineBase += cursor;
                freshLine = false;
                continue continuedLine;
              }
              final gap = line.substring(cursor, match?.start ?? line.length);
              if (_ended &&
                  (_isWhitespace(gap) == false ||
                      (match != null && match[0] != '{' && match[0] != ';'))) {
                _emit(lineBase + cursor);
                _found = true;
                _state = _ParserState.moves;
              }
              _gap(gap);
              if (match == null) return;
              cursor = match.end;
              final frame = _stack[_stack.length - 1];
              var token = match[0];
              if (token != null) {
                if (token == ';') {
                  _lossless = false;
                  return;
                } else if (token.startsWith('\$')) {
                  if (parseMoves) _handleNag(int.parse(token.substring(1)));
                } else if (token == '!') {
                  if (parseMoves) _handleNag(1);
                } else if (token == '?') {
                  if (parseMoves) _handleNag(2);
                } else if (token == '!!') {
                  if (parseMoves) _handleNag(3);
                } else if (token == '??') {
                  if (parseMoves) _handleNag(4);
                } else if (token == '!?') {
                  if (parseMoves) _handleNag(5);
                } else if (token == '?!') {
                  if (parseMoves) _handleNag(6);
                } else if (token == '1-0' || token == '0-1' || token == '1/2-1/2' || token == '*') {
                  if (_depth == 0) {
                    _ended = _sawResult = true;
                    if (token != '*') {
                      final declared = _gameHeaders['Result'];
                      if (declared != null && declared != token) {
                        _lossless = false;
                      }
                      _gameHeaders['Result'] = token;
                    }
                  }
                } else if (token == '(') {
                  if (strict && _depth >= 64) {
                    throw const FormatException('PGN variations are too deeply nested.');
                  }
                  if (parseMoves) {
                    _stack.add(_ParserFrame(parent: frame.parent, root: false));
                  } else {
                    _lazyDepth++;
                  }
                } else if (token == ')') {
                  if (strict && _depth == 0) {
                    throw const FormatException('Malformed PGN variation.');
                  }
                  if (parseMoves) {
                    if (_stack.length > 1) _stack.removeLast();
                  } else {
                    _lazyDepth--;
                  }
                } else if (token == '{') {
                  final openIndex = match.end;
                  _state = _ParserState.comment;
                  if (openIndex < line.length) {
                    final beginIndex = line[openIndex] == ' ' ? openIndex + 1 : openIndex;
                    line = line.substring(beginIndex);
                    lineBase += beginIndex;
                  } else if (openIndex == line.length) {
                    return;
                  }
                  continue continuedLine;
                } else {
                  if (token == 'Z0' || token == '0000' || token == '@@@@') {
                    token = '--';
                  } else if (token.startsWith('0')) {
                    token = token.replaceAll('0', 'O');
                  }
                  _seenMove = true;
                  if (!parseMoves) continue;
                  if (++_nodes > 20000) {
                    throw const FormatException('PGN has too many moves.');
                  }
                  if (frame.node != null) {
                    frame.parent = frame.node!;
                  }
                  frame.node = PgnChildNode(
                    PgnNodeData(san: token, startingComments: frame.startingComments),
                  );
                  frame.startingComments = null;
                  frame.root = false;
                  frame.parent.children.add(frame.node!);
                }
              }
            }
          }

        case _ParserState.comment:
          {
            final closeIndex = line.indexOf('}');
            if (closeIndex == -1) {
              if (parseMoves) _commentBuf.add(line);
              return;
            } else {
              final endIndex = closeIndex > 0 && line[closeIndex - 1] == ' '
                  ? closeIndex - 1
                  : closeIndex;
              if (parseMoves) _commentBuf.add(line.substring(0, endIndex));
              _handleComment();
              line = line.substring(closeIndex + 1);
              lineBase += closeIndex + 1;
              _state = _ParserState.moves;
              freshLine = false;
            }
          }
      }
    }
  }

  void _handleNag(int nag) {
    final frame = _stack[_stack.length - 1];
    if (frame.node != null) {
      frame.node!.data.nags ??= [];
      frame.node!.data.nags?.add(nag);
    }
  }

  void _handleComment() {
    if (!parseMoves) return;
    final frame = _stack[_stack.length - 1];
    final comment = _commentBuf.join('\n');
    _commentBuf = [];
    if (frame.node != null) {
      frame.node!.data.comments ??= [];
      frame.node!.data.comments?.add(comment);
    } else if (frame.root) {
      _gameComments.add(comment);
    } else {
      frame.startingComments ??= [];
      frame.startingComments!.add(comment);
    }
  }
}
