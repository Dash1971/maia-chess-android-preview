part of '../main.dart';

class AnalysisSession {
  static const maxPgnBytes = 5 * 1024 * 1024;

  const AnalysisSession({
    required this.positions,
    required this.uciMoves,
    required this.sanMoves,
    required this.pgn,
  });

  final List<String> positions;
  final List<String> uciMoves;
  final List<String> sanMoves;
  final String pgn;

  Map<String, Object> toJson() => {
    'positions': positions,
    'uciMoves': uciMoves,
    'sanMoves': sanMoves,
    'pgn': pgn,
  };

  factory AnalysisSession.fromJson(Map<String, dynamic> json) =>
      AnalysisSession.fromPgn(json['pgn'] as String);

  factory AnalysisSession.fromTree(NativeTree tree) {
    final nodes = tree.root.nodesOn(tree.playedPath).toList();
    final branches = tree.root.branchesOn(tree.playedPath).toList();
    return AnalysisSession(
      positions: nodes.map((node) => node.position.fen).toList(),
      sanMoves: branches.map((node) => node.sanMove.san).toList(),
      uciMoves: [
        for (var i = 0; i < branches.length; i++)
          standardUci(nodes[i].position, branches[i].sanMove.move),
      ],
      pgn: tree.export(),
    );
  }

  // Keep the isolate closure out of widget methods: another closure in the
  // same method can make it capture an unsendable State/BuildContext as well.
  static Future<AnalysisSession> fromPgnAsync(String source) =>
      Isolate.run(() => AnalysisSession.fromPgn(source));

  static dc.Position validateFen(String fen) {
    try {
      // Native Stockfish terminates the process on unsupported FENs. Validate
      // before *any* engine call, including restored/imported positions.
      final value = fen.trim();
      final fields = value.split(' ');
      if (value.length > 200 ||
          fields.length != 6 ||
          RegExp(r'[\r\n\t]').hasMatch(value)) {
        throw const FormatException('Expected a single six-field FEN.');
      }
      final halfmoves = int.tryParse(fields[4]);
      final fullmoves = int.tryParse(fields[5]);
      if (halfmoves == null ||
          halfmoves < 0 ||
          halfmoves > 32767 ||
          fullmoves == null ||
          fullmoves < 1 ||
          fullmoves > 100000) {
        throw const FormatException('Move counters exceed engine limits.');
      }
      final position = dc.Chess.fromSetup(dc.Setup.parseFen(value));
      for (final side in dc.Side.values) {
        final pieces = position.board.pieces.where(
          (entry) => entry.$2.color == side,
        );
        final counts = <dc.Role, int>{};
        for (final entry in pieces) {
          counts.update(entry.$2.role, (n) => n + 1, ifAbsent: () => 1);
        }
        final pawns = counts[dc.Role.pawn] ?? 0;
        final extra =
            max(0, (counts[dc.Role.queen] ?? 0) - 1) +
            max(0, (counts[dc.Role.rook] ?? 0) - 2) +
            max(0, (counts[dc.Role.bishop] ?? 0) - 2) +
            max(0, (counts[dc.Role.knight] ?? 0) - 2);
        if (pieces.length > 16 || pawns > 8 || extra > 8 - pawns) {
          throw const FormatException(
            'Impossible material for standard chess.',
          );
        }
      }
      if (!RegExp(r'^(?:K?Q?k?q?|-)$').hasMatch(fields[2])) {
        throw const FormatException('Expected standard castling rights.');
      }
      return position;
    } catch (error) {
      throw FormatException('Invalid chess position: $error');
    }
  }

  static void _validatePgnTokens(String source) {
    var movetext = source.replaceFirst('\ufeff', '');
    movetext = movetext.replaceAll(
      RegExp(r'\[[A-Za-z0-9][A-Za-z0-9_+#=:-]*\s+"(?:[^"\\]|\\["\\])*"\]'),
      ' ',
    );
    movetext = movetext.replaceAll(RegExp(r'^\s*%.*$', multiLine: true), ' ');

    final uncommented = StringBuffer();
    var inBraceComment = false;
    var inLineComment = false;
    for (final codeUnit in movetext.codeUnits) {
      final character = String.fromCharCode(codeUnit);
      if (inBraceComment) {
        if (character == '}') inBraceComment = false;
        continue;
      }
      if (inLineComment) {
        if (character == '\n' || character == '\r') {
          inLineComment = false;
          uncommented.write(' ');
        }
        continue;
      }
      if (character == '{') {
        inBraceComment = true;
      } else if (character == ';') {
        inLineComment = true;
      } else if (character == '}') {
        throw const FormatException('Malformed PGN comment.');
      } else {
        uncommented.write(character);
      }
    }
    if (inBraceComment) {
      throw const FormatException('Malformed PGN comment.');
    }

    movetext = uncommented.toString();
    var variationDepth = 0;
    for (final character in movetext.codeUnits) {
      if (character == 0x28 && ++variationDepth > 64) {
        throw const FormatException('PGN variations are too deeply nested.');
      }
      if (character == 0x29 && --variationDepth < 0) {
        throw const FormatException('Malformed PGN variation.');
      }
    }
    if (variationDepth != 0) {
      throw const FormatException('Malformed PGN variation.');
    }

    movetext = movetext.replaceAll(RegExp(r'\d+\.(?:\.\.)?'), ' ');
    movetext = movetext.replaceAll(
      RegExp(
        r'(?:[NBKRQ]?[a-h]?[1-8]?[-x]?[a-h][1-8](?:=?[nbrqkNBRQK])?|[pnbrqkPNBRQK]?@[a-h][1-8]|O-O-O|0-0-0|O-O|0-0)[+#]?|--|Z0|0000|@@@@|\$\d{1,4}|[?!]{1,2}|\(|\)|\*|1-0|0-1|1/2-1/2',
      ),
      ' ',
    );
    if (movetext.trim().isNotEmpty) {
      throw const FormatException('The PGN contains invalid movetext.');
    }
  }

  factory AnalysisSession.fromFen(String fen) {
    final position = validateFen(fen);
    return AnalysisSession(
      positions: [position.fen],
      uciMoves: const [],
      sanMoves: const [],
      pgn: dc.PgnGame(
        headers: {
          'Event': 'Mobile Maia Analysis',
          'SetUp': '1',
          'FEN': fen.trim(),
          'Result': '*',
        },
        moves: dc.PgnNode<dc.PgnNodeData>(),
        comments: const [],
      ).makePgn(),
    );
  }

  factory AnalysisSession.start() => AnalysisSession.fromFen(dc.kInitialFEN);

  factory AnalysisSession.fromPgn(String source) {
    if (source.length > maxPgnBytes ||
        utf8.encode(source).length > maxPgnBytes) {
      throw const FormatException('PGN is too large.');
    }
    _validatePgnTokens(source);
    final parsed = dc.PgnGame.parsePgn(
      source.trim(),
      initHeaders: dc.PgnGame.emptyHeaders,
    );
    final baseFen = parsed.headers['FEN'] ?? dc.kInitialFEN;
    validateFen(baseFen);
    // Validate every branch, not just the displayed mainline.
    final tree = NativeTree.fromPgn(source);
    if (tree.root.children.isEmpty &&
        parsed.headers.isEmpty &&
        source.trim() != '*') {
      throw const FormatException('The PGN contains no game.');
    }
    dc.Position replay = dc.Chess.fromSetup(dc.Setup.parseFen(baseFen));
    final positions = <String>[replay.fen];
    final uciMoves = <String>[];
    final sanMoves = tree.root.mainline
        .map((node) => node.sanMove.san)
        .toList();
    for (final san in sanMoves) {
      final move = replay.parseSan(san);
      if (move == null) throw FormatException('Illegal PGN move: $san');
      uciMoves.add(standardUci(replay, move));
      replay = replay.playUnchecked(move);
      positions.add(replay.fen);
    }
    return AnalysisSession(
      positions: List.unmodifiable(positions),
      uciMoves: List.unmodifiable(uciMoves),
      sanMoves: List.unmodifiable(sanMoves),
      pgn: parsed.makePgn().trim(),
    );
  }
}
