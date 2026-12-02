part of '../main.dart';

/// Chessground/dartchess can express standard castling as king onto rook.
/// Engines, saved moves and PGN use the king's destination (e1g1/e1c1, etc.).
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
