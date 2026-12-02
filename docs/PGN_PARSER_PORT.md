# Public native PGN API path

Draft source for [#320](https://github.com/Dash1971/maia-chess-android-preview/issues/320),
stacked on [#337](https://github.com/Dash1971/maia-chess-android-preview/pull/337).
No publication or installed-device qualification is claimed.

## Complete flow and API dependency

Pinned Lichess Mobile `d675ab834b246d1fffdb8b4e7ee770738929533d` calls public
[parseMultiGameLazy from Import PGN](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/more/import_pgn_screen.dart).
One record opens Analysis with the original input. Several records open its
[header-only chooser](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/analysis/pgn_games_list_screen.dart).
Selection passes the record's raw PGN to
[AnalysisController's public parsePgn](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/analysis/analysis_controller.dart#L228)
and native position tree.

Maia follows that public-API path, retaining file/pasted/shared entry points,
Analysis/Recent destinations, fixed panes, orientation, Back/Home ownership and
Maia/e-board capabilities. Listing allocates headers and empty native root
placeholders, not move ASTs. Only selected Analysis records construct moves and
positions. Explicit Recent import validates every record before atomic commit
and writes original raw text. An invalid unselected game does not block another
Analysis choice. Lichess's compared import chain has no local collection-to-Recent
action; Maia's D44 archive and cancellation contracts are separate app boundaries.

The installed dependency is **dartchess 0.15.0**, commit
[`a95e0bc430e81e352bd368eb105838278f313515`](https://github.com/lichess-org/dartchess/tree/a95e0bc430e81e352bd368eb105838278f313515).
The inspected [public API source](https://github.com/lichess-org/dartchess/blob/a95e0bc430e81e352bd368eb105838278f313515/lib/src/pgn.dart)
SHA-256 is `7e4fe80dbea08768dd4960f3dc8047f0359d058700cb79fada6a4d78c9b05102`.
It is an API reference, not imported private parser code.

## Temporary boundary repair

The 389-line private fork is deleted. Its
[dated source](https://github.com/Dash1971/maia-chess-android-preview/blob/3ba5530cad4397a757acd88872a013758190b83b/lib/src/lichess/model/common/pgn.dart)
and full-source comparison remain historical evidence only. No copied parser
frames, SAN/token regex, NAG/comment grammar or custom AST remains.

The entirely app-owned `lib/src/pgn_parser.dart` uses native lazy headers/raw
records and public `parsePgn`. It passes `emptyHeaders` directly because
`PgnLazyGame.toPgnGame()` otherwise swaps back to default headers. This avoids
inventing missing historical archive metadata; display fallbacks remain separate.

A temporary raw-record framer repairs three reproduced native defects:

- Header-looking lines in brace comments must not create false games.
- Top-level results separate headerless games, including following SAN without
  move numbers. Trailing comments and NAGs stay with their game.
- A bare draw token must retain its Result despite the native regex's extra slash.
  Asterisk still preserves a declared Result.

Native code owns move/comment/NAG parsing, ASTs and serialization. Raw strings
and ordered offsets survive repeated identical records. CR/CRLF are normalized
only for native parsing. Upstream report drafts are prepared, **not posted**.
Remove the temporary adapter when a released public API passes these framing,
result, source-identity and complete chooser/Analysis/Recent regressions.
The [inventory](../lib/src/lichess/UPSTREAM.md) separates this local glue from
copied production code.

## Leniency, integrity and resource bounds

Movetext follows native Lichess leniency: unknown tokens such as `GARBAGE` and
`e9` are skipped, and incomplete comments/variations receive native handling.
Strict skipped-token/balance tests were implementation assumptions, not owner
decisions. They now assert native results. Error-route fixtures use genuinely
illegal standard moves, retaining atomic error/no-write/cancellation assertions.

All-unknown text can open an empty native game. Text after a top-level result
can form another native-empty raw record. Raw identity keeps opaque legacy
content distinct from a real empty game; this behavior is explicit rather than
hidden behind another local grammar.

Resource and data-integrity checks are separate:

- The shared 5 MiB UTF-8 preflight runs before native/lazy parsing.
- A 64-level variation resource bound is collected without moves and checked
  before selected/full native parsing. Listing a deep unselected record remains
  possible; selecting it fails the resource check.
- Native parsing first constructs the selected record's complete AST. An
  iterative count rejects over 20,000 nodes before expensive position-tree
  construction. This is **not incremental native node admission** or a parser
  allocation budget. Input bytes bound the work; host memory/heartbeat evidence
  is not a phone performance guarantee.
- Standard FEN and all-branch legality checks run before engine use and before
  atomic Recent commit. Lexical leniency does not bypass position safety.
  Mutation/readability limits remain the #337 native-tree boundary.
- Progress reports completed validated records, drains before writes and remains
  monotonic. It does not claim native token-by-token progress or a time estimate.

D44 comparison uses native serialization where it preserves content. Raw fallback
protects source-only line/escape comments, duplicate headers, conflicting results
and opaque empty legacy content. The framer already observes those delimiters;
no separate fingerprint lexer remains. Imports and comparison do not rewrite
existing stored games.

## Source accounting

Physical Dart lines include imports, comments and blanks. Against previous parser
head `3ba5530`, the old module had 48 app-owned wrapper lines and 341
adapted/copied lines by source origin. **All 389 modified private-fork lines
required local maintenance.** All **200** replacement lines are app-maintained;
calling public APIs does not classify them as upstream code.

| Parser source-origin bucket | Old fork | Public API adapter | Change |
| --- | ---: | ---: | ---: |
| App-owned | 48 | 200 | +152 |
| Copied/adapted | 341 | 0 | -341 |
| Generated | 0 | 0 | 0 |
| **Module total** | **389** | **200** | **-189** |

At the frozen correction `be3590a`, one obsolete integration argument removed
one additional line: runtime -190 versus `3ba5530` (app +151, copied/adapted -341,
generated unchanged). Tests added 100 lines, giving -90 across all Dart. The
copied/adapted reduction is the deleted fork's 341-line source-origin slice;
all 389 old lines still required local maintenance.

The current whole PR against corrected #337 parent `3467e335` measures:

| Full checkout | Corrected parent | Public API adapter | Change |
| --- | ---: | ---: | ---: |
| App-owned runtime | 32,624 | 32,548 | -76 |
| Copied/adapted runtime | 8,137 | 8,137 | 0 |
| Generated runtime | 23,706 | 23,706 | 0 |
| **Runtime total** | **64,467** | **64,391** | **-76** |
| Tests/integration | 50,526 | 50,767 | +241 |
| Dart tools/fixtures | 1,069 | 1,069 | 0 |
| **All Dart** | **116,062** | **116,227** | **+165** |

The three test-driver lines formerly included in runtime are classified as tests
on both sides; that correction creates no reduction. Future parent/controller
deletions are not counted. Package pins, dependencies, generated output, persisted
schema and shared build helpers are unchanged. The direct dartchess dependency
keeps its GPL-3.0 license/notice/About entry; the framer is not a copied parser.

## Validation and channel boundary

Coverage includes native defaults/missing headers, lenient tokens, annotations,
raw duplicates/offsets, fake comment headers followed by real game metadata,
byte/depth/node boundaries, selected-only replay, atomic import/dedup, progress,
10,000 near-limit games, export, recovery and child ownership. Failed intermediate
runs remain evidence. No deadline is increased.

This is a Preview app migration. Stable needs the coherent rules/tree/import
promotion and its own application checks; an isolated parser port cannot provide
that behavior. Shared tooling is unchanged. No merge, publication, physical-device
or installed-upgrade acceptance is claimed.
