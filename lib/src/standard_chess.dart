// Mobile Maia's standard-chess model, engine and saved-UCI boundary.
// Rule generation and legality come directly from dartchess; notation helpers
// come from the pinned Lichess excerpt imported below.
import 'package:dartchess/dartchess.dart' as dc;

import 'lichess/model/common/chess.dart';

dc.NormalMove standardCastlingMove(dc.Piece? piece, dc.NormalMove move) {
  final uci = piece?.role == dc.Role.king ? altCastles[move.uci] : null;
  return uci == null ? move : dc.NormalMove.fromUci(uci);
}

/// One legal move per model vocabulary entry; no duplicate castling aliases.
List<dc.NormalMove> standardLegalMoves(dc.Position position) => [
  for (final entry in position.legalMoves.entries)
    for (final to in entry.value.squares)
      if (isPromotionPawnMove(position, dc.NormalMove(from: entry.key, to: to)))
        for (final role in [
          dc.Role.queen,
          dc.Role.rook,
          dc.Role.bishop,
          dc.Role.knight,
        ])
          dc.NormalMove(from: entry.key, to: to, promotion: role)
      else
        dc.NormalMove(from: entry.key, to: to),
];

/// Maia's standard-chess vocabulary and saved UCI use the king's destination.
String standardUci(dc.Position position, dc.Move move) => move is dc.NormalMove
    ? standardCastlingMove(position.board.pieceAt(move.from), move).uci
    : move.uci;

dc.Position playSan(dc.Position position, String san) {
  final move = position.parseSan(san);
  if (move == null) throw FormatException('Illegal chess move: $san');
  return position.playUnchecked(move);
}

/// Captured material of an already legal move, including en passant.
dc.Role? capturedRole(dc.Position position, dc.Move move) {
  if (move is! dc.NormalMove) return null;
  final target = position.board.pieceAt(move.to);
  if (target?.color == position.turn.opposite) return target!.role;
  return position.board.roleAt(move.from) == dc.Role.pawn &&
          move.to == position.epSquareOf(dc.EnPassantMode.legal) &&
          move.from.file != move.to.file
      ? dc.Role.pawn
      : null;
}

/// Validate serialized FENs at the boundary; no parallel hash history is kept.
Iterable<dc.Position> positionsFromFens(Iterable<String> fens) =>
    fens.map((fen) => dc.Chess.fromSetup(dc.Setup.parseFen(fen)));
