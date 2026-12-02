# Imported annotations in Review and Analysis

Draft source for [#311](https://github.com/Dash1971/maia-chess-android-preview/issues/311),
not yet merged or published. Stable promotion requires its separate 2.7 checks.

The existing notation area displays root introductions, branch introductions,
move comments and nested-variation explanations directly from the native tree.
Reading them does not require Stockfish to finish or remain enabled. Text stays
in its original language; clock/evaluation/diagram commands remain metadata.

Mainline moves retain the two-column layout. A comment splits a paired row when
necessary so White's explanation appears before Black's reply. Variations retain
their current indentation and navigation. Root navigation reveals the beginning
of the introduction, including a tree with no played moves. Editable takeback
tails remain visible after the actual played endpoint without becoming played
moves. Per-build line projections reuse the native branches; no view store is
added. Paragraphs wrap with system text scaling; exceptionally
large comments use bounded text paragraphs to avoid shaping a multi-megabyte
string as one paragraph. Every grapheme remains readable and export is unchanged.

The NAG symbol table is the pinned Lichess table. Existing six-category markings
and colors remain; imported quality symbols are not duplicated by their restored
classification. General symbols such as equality, advantage and unclear position
appear alongside SAN. Unknown NAGs display no symbol and remain in PGN.

This adds no annotation store, visibility preferences, engine settings or practice
mode. Reanalysis keeps the established #61 replacement of evaluation/quality
annotations; prose and general NAGs remain. Include analysis only affects the
exported copy. The source retains comments, clocks, symbols, headers and branches.

Compared upstream flow: `widgets/pgn.dart` at
[`d675ab834b246d1fffdb8b4e7ee770738929533d`](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/widgets/pgn.dart)
reads root and branch text independently of evaluation and appends standard NAG
symbols. The same file is unchanged at inspected main `f480b38928103f3ba6d5679e34cf544093e42963`.
Only the symbol slice is copied; current-pane rendering is local integration.
The [inventory](../lib/src/lichess/UPSTREAM.md) records exact source and adaptation.

Tests cover Review/standalone Analysis with unfinished engine requests and
assistance off, correct comment ordering, nested introductions, save/reopen,
reanalysis/export, unknown glyphs, Unicode/large text, and existing variation and
hold-arrow navigation. Actual final integrated Android qualification remains
required before publication.
