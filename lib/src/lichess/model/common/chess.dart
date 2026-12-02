// Common standard-chess operations, ported by pattern from Lichess Mobile.
// Source: d675ab834b246d1fffdb8b4e7ee770738929533d, model/common/chess.dart.
// Lichess Mobile is GPL-3.0; see UPSTREAM.md for the scoped Maia adaptations.
import 'package:dartchess/dartchess.dart' as dc;

/// Chessground/dartchess can express standard castling as king onto rook.
/// Maia's model and persisted UCI use the king's destination (e1g1/e1c1, etc.).
/// This only translates the gesture; callers still check legality/turn/rights.
dc.NormalMove standardCastlingMove(dc.Piece? piece, dc.NormalMove move) {
  if (piece != null &&
      piece.role == dc.Role.king &&
      move.from.file == 4 &&
      move.from.rank == (piece.color == dc.Side.white ? 0 : 7) &&
      move.to.rank == move.from.rank &&
      (move.to.file == 0 || move.to.file == 7)) {
    return dc.NormalMove(
      from: move.from,
      to: dc.Square.fromCoords(
        move.to.file == 0 ? dc.File.c : dc.File.g,
        move.from.rank,
      ),
    );
  }
  return move;
}

/// One legal move per model vocabulary entry; no duplicate castling aliases.
List<dc.NormalMove> standardLegalMoves(dc.Position position) => [
  for (final entry in position.legalMoves.entries)
    for (final to in entry.value.squares)
      if (position.board.roleAt(entry.key) == dc.Role.pawn &&
          (to.rank == dc.Rank.first || to.rank == dc.Rank.eighth))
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
          move.to == position.epSquare &&
          move.from.file != move.to.file
      ? dc.Role.pawn
      : null;
}
