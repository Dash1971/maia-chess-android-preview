# Lichess standard-chess source boundary

Reference: [lichess-org/mobile at d675ab834b246d1fffdb8b4e7ee770738929533d](https://github.com/lichess-org/mobile/tree/d675ab834b246d1fffdb8b4e7ee770738929533d).
Lichess Mobile copyright belongs to its contributors; its source is GPL-3.0-or-later.
Mobile Maia's root AGPL-3.0-only licence and existing third-party notices remain
applicable. These two small files are ports by pattern, not unmodified copies.

| Local file | Upstream reference | Adaptation |
| --- | --- | --- |
| `model/common/chess.dart` | [`lib/src/model/common/chess.dart`](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/chess.dart) | Use dartchess immutable Position, legal moves and SAN directly. A small standard-chess UCI boundary maps native king-to-rook castling to Maia's king-destination vocabulary and saved/engine UCI. Expand promotions once. `standardCastlingMove` retains the existing approved board gesture adapter. |
| `model/offline_computer/offline_rules.dart` | [`lib/src/model/offline_computer/offline_computer_game_controller.dart`](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/offline_computer/offline_computer_game_controller.dart), `_applyMove`, `claimThreefoldDraw`, `_onFlag` | Share immutable rules and adjudication helpers across the existing GamePage. Correct the upstream board-only repetition check; apply the owner's explicit claim/mandatory-draw decision and preserve Maia's side-specific timeout material rule. No upstream controller, storage framework, UI, or engine is copied. |

The upstream repetition condition compares only `board` and uses `== 3`.
It is deliberately not copied: turn, castling and legally available en passant
are part of repetition identity, and a declined claim remains available.
The actual surviving played path supplies occurrences; an arbitrary starting
FEN and Maia's separate neural-history prefix do not create earlier occurrences.

The source inventory above is also the production-line classification boundary:
these files are ported/adapted source, rather than a wholesale copied subsystem.
All other app files retain their existing ownership; generated localization and
the vendored Chessground renderer are counted separately.
