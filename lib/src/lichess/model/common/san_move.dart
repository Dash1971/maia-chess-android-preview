// Maia offline-core copy, adapted from Lichess Mobile d675ab8.
// GPL-3.0; adaptation inventory and upstream source: ../../UPSTREAM.md.

import 'package:dartchess/dartchess.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'san_move.freezed.dart';

/// Move represented with UCI notation
typedef UCIMove = String;

/// Represents a [Move] with its associated SAN.
@Freezed(map: FreezedMapOptions.none, when: FreezedWhenOptions.none, copyWith: false, fromJson: false, toJson: false)
sealed class const SanMove._() with _$SanMove {
  const factory(String san, Move move) = _SanMove;

  bool get isCheck => san.endsWith('+');
  bool get isCheckmate => san.endsWith('#');
  bool get isCapture => san.contains('x');
  // Using startsWith here because of possible check/checkmate symbol at the end.
  // It's sufficient to check for O-O here, because that of course also covers O-O-O.
  bool get isCastles => san.startsWith('O-O');
}

/// Get king takes rook castling notations from alternate notation, e.g. e1a1 for O-O-O and e1h1 for O-O.
const kingTakesRookCastles = {'e1c1': 'e1a1', 'e1g1': 'e1h1', 'e8c8': 'e8a8', 'e8g8': 'e8h8'};
