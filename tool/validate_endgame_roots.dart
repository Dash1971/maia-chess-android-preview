// Host-only legality and technique checks for the tablebase authoring worker.
import 'dart:convert';
import 'dart:io';

import 'package:chess/chess.dart' as chess;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:maia_chess/src/endgame_positions.dart';

Future<void> main() async {
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final request = jsonDecode(line) as Map;
    final key = request['key'] as String,
        phase = request['technique'] as String;
    final result = <String, String>{};
    final source = request['sourceFen'] as String;
    final game = chess.Chess.fromFEN(source);
    final material =
        source.split(' ').first.replaceAll(RegExp('[1-8/]'), '').split('')
          ..sort();
    final legal = game.generate_moves();
    for (final uci in (request['moves'] as List).cast<String>()) {
      final move = legal
          .where(
            (m) =>
                '${m.fromAlgebraic}${m.toAlgebraic}${m.promotion?.name ?? ''}' ==
                uci,
          )
          .firstOrNull;
      if (move == null || move.captured != null || move.promotion != null) {
        continue;
      }
      game.move(move);
      final child = game.fen;
      game.undo();
      if (child.split(' ')[3] != '-') continue;
      final fen = '${child.split(' ').take(2).join(' ')} - - 0 1';
      final pieces =
          fen.split(' ').first.replaceAll(RegExp('[1-8/]'), '').split('')
            ..sort();
      if (pieces.join() != material.join()) continue;
      if (!validEndgameStart(fen)) continue;
      final p = dc.Chess.fromSetup(dc.Setup.parseFen(fen));
      final pawn = p.board.pawns.intersect(p.board.white).first;
      if (key.startsWith('pawnWin/') || key.startsWith('pawnDraw/')) {
        if (!validPawnDrillTheme(fen, phase)) continue;
      }
      if (key.startsWith('lucena/')) {
        final king = p.board.kingOf(dc.Side.white)!,
            defender = p.board.kingOf(dc.Side.black)!;
        final rook = p.board.rooks.intersect(p.board.white).first!;
        if (pawn == null ||
            pawn.rank != 6 ||
            pawn.file == 0 ||
            pawn.file == 7 ||
            king.rank != 7 ||
            king.file != pawn.file ||
            defender.rank < 5 ||
            (defender.file - pawn.file).abs() > 3 ||
            !((pawn.file < rook.file && rook.file < defender.file) ||
                (defender.file < rook.file && rook.file < pawn.file))) {
          continue;
        }
      }
      if (key.startsWith('philidor/')) {
        final king = p.board.kingOf(dc.Side.white)!,
            defender = p.board.kingOf(dc.Side.black)!;
        final rook = p.board.rooks.intersect(p.board.black).first!;
        if (pawn == null || defender.file != pawn.file || defender.rank < 6) {
          continue;
        }
        if (phase == 'barrier' &&
            (rook.rank != 5 || king.rank > 4 || pawn.rank > 4)) {
          continue;
        }
        if (phase == 'rear-checks' &&
            (rook.rank != 0 || pawn.rank != 5 || king.rank > 5)) {
          continue;
        }
      } else {
        final defender = chess.Chess.fromFEN(fen.replaceFirst(' w ', ' b '));
        if (defender.generate_moves().any(
          (m) => m.captured != null && m.captured != chess.PieceType.PAWN,
        )) {
          continue;
        }
      }
      result[fen] = uci;
    }
    stdout.writeln(jsonEncode(result));
  }
}
