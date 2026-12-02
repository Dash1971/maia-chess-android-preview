# Shared native PGN parser

Draft source work for [#320](https://github.com/Dash1971/maia-chess-android-preview/issues/320),
stacked on the native tree in [#337](https://github.com/Dash1971/maia-chess-android-preview/pull/337).
No release, merge or installed-device qualification is claimed.

## Complete flow and source reference

Pinned Lichess Mobile `d675ab834b246d1fffdb8b4e7ee770738929533d` uses
[Import PGN](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/more/import_pgn_screen.dart)
through native lazy games to its
[game chooser](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/analysis/pgn_games_list_screen.dart).
One game opens Analysis; several games retain a chooser and validate the selected
native game. Mobile Maia retains its existing file/text/shared import entry
points, Analysis/Recent destination, approved fixed panes, orientation, Back/Home
ownership and Maia/e-board capabilities. D01 holds, D15 recorded analysis,
D48 layout and D50 conversion remain unchanged.

The app now has one PGN lexer. AnalysisSession, native tree import/copy, collection
framing, Recent single-game validation/export, import fingerprints and portable
analysis annotation reads/writes use it. The collection visitor validates/discards
one native AST at a time instead of retaining every game's parsed move tree.
Analysis listing reads headers without allocating move nodes; a bad unselected
game remains selectable and fails only when selected. Archive import strictly
validates all games before publishing any files. Progress advances after validated
games and remains monotonic through the existing import phases.

Deleted implementations: AnalysisSession._validatePgnTokens,
PgnCollection's character splitter, RecentGamesPgn._validateSingleGame, and the
fingerprint header/comment walk. No custom guard followed by a second public
parser remains. Existing native PGN models and serializers remain authoritative;
no app AST, persisted schema, controller, preferences or compatibility reader is
added. Ordinary import/export retains native PgnGame serialization, avoiding a
Root comment-metadata reordering that would change import identities.

## Small scoped upstream adaptation

The source is dartchess **v0.15.0**, commit
[`a95e0bc430e81e352bd368eb105838278f313515`](https://github.com/lichess-org/dartchess/tree/a95e0bc430e81e352bd368eb105838278f313515),
not the Mobile source pin. Its
[`lib/src/pgn.dart`](https://github.com/lichess-org/dartchess/blob/a95e0bc430e81e352bd368eb105838278f313515/lib/src/pgn.dart)
SHA-256 is `7e4fe80dbea08768dd4960f3dc8047f0359d058700cb79fada6a4d78c9b05102`.
The copied private frame/state and parser/helper slice is246 lines, from
L688–698 and L738–971. Public node/comment/serializer classes stay in the existing
dartchess dependency. No extra package or generator is introduced. A nested analysis_options.yaml
keeps copied Dart at the pinned upstream100-column width; app code retains its
existing formatter settings and SDK pin.

The public native helpers cannot meet all retained contracts: parsePgn skips
unrecognized movetext; parseMultiGameLazy splits tag-looking text inside comments
and combines multiple headerless games. A retained primary-source probe and tests
reproduce these cases. The scoped copy keeps the native lexer and frame/comment/
NAG behavior, adding only:

- Raw game spans and visitor emission for correct collection framing, including
  headerless records and innocent tag/result text inside comments.
- Strict skipped-token, unclosed-comment/variation, depth64 and20k-move diagnostics;
  the existing5MiB UTF-8 boundary applies before parsing. Header-only chooser
  traversal uses a depth counter and allocates no move nodes.
- Progress offsets and bounded source records; no app-specific syntax tree.
- Native lexer metadata for duplicate headers, conflicting Result declarations,
  line comments and escape lines. Fingerprinting keeps raw identity whenever the
  serializer would discard information, without another token walk.
- Offset header matching and removal of unused streaming/chunk buffering.
- Correction of the native draw-result regex's extra trailing slash. An asterisk
  still preserves a declared Result, matching the existing native semantics.

Semicolon comments and percent escape lines retain the native parser's existing
serialization behavior; raw archived imports and raw fingerprints preserve their
source. Brace comments, unknown embedded commands, NAGs, clocks and evaluations
retain native round-trip support. This port does not add annotation visibility
controls or mistake practice. Readability is separate #311 work.

## License and source accounting

The [dartchess GPL-3.0 license](https://github.com/lichess-org/dartchess/blob/a95e0bc430e81e352bd368eb105838278f313515/LICENSE)
is independently pinned at blob `f288702d2fa16d3cdf0035b15a9fcbc552cd88e7`.
Its bytes match the already bundled [GPL text](../lib/src/lichess/LICENSE), and the
parser is separately attributed in notices/About. Mobile Maia remains AGPL-3.0-only.
The [upstream inventory](../lib/src/lichess/UPSTREAM.md) records this source and
every adaptation separately from Lichess Mobile.

Physical Dart lines against corrected #337 head `f21eef4`, including comments and
blanks. The new389-line file is48 app-owned wrapper/import/bounds lines and341
adapted native parser lines. That section grows 95 physical lines over the
246-line assembled excerpt, including local strictness/framing changes and
formatting; it is not 341 verbatim upstream lines. Copied/adapted code still
requires sync review. No growth is hidden in
generated files. Tests include their own list convenience helper.

| Category | Parent | Parser port | Change |
| --- | ---: | ---: | ---: |
| App-owned runtime | 32,366 | 32,136 | -230 |
| Copied/adapted runtime | 8,143 | 8,484 | +341 |
| Generated runtime | 23,624 | 23,624 | 0 |
| **Runtime total** | **64,133** | **64,244** | **+111** |
| Tests/integration | 49,786 | 49,927 | +141 |
| Dart tools/fixtures | 1,069 | 1,069 | 0 |
| **All Dart** | **114,988** | **115,240** | **+252** |

The port removes four app token walks while sharing one maintained upstream
parser. Shared parsed-tree construction and immutable native snapshots already
belong to the parent; this parser port does not count that reduction twice. Total runtime source grows111 lines;
future controller deletions are not counted before they exist. The earlier tree
converter remains157 maintained lines plus its8-line exception, separately
tracked under [#77](https://github.com/Dash1971/maia-chess-android-preview/issues/77).
This parser adds no legacy reader or reset/drop policy.

## Validation and channel boundary

Required checks cover strict/lazy framing, annotated round trips, multi-game and
selected-game rejection, metadata-safe duplicate detection,5MiB UTF-8 boundaries,
depth/move budgets, progress/heartbeat, source/editor/Continue ownership, clocks,
portable grades, unsafe FENs and the native tree oracle. Whole-checkout analysis
includes tool/integration sources; exact results and cleanup hashes belong in the
PR evidence. Host checks are not APK, device or installed-upgrade qualification.

This is a Preview app migration. Stable needs the coherent rules/tree/import
feature promotion and its own checks; an isolated parser/tooling port would not
provide that app behavior. Shared build, verification and cleanup helpers are
unchanged, so no tooling companion PR applies. No channel publication is authorized.
