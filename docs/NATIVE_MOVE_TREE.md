# Native move tree migration

Source implementation for [#317](https://github.com/Dash1971/maia-chess-android-preview/issues/317),
stacked on the dartchess rules migration (#316) and Review position handoffs (#332).
This document describes source behavior, not a publication or permission to merge.

## Upstream boundary

The mutable `Node`, `Root`, `Branch`, compact `UciPath`/`UciCharPair` and `SanMove`
come from Lichess Mobile at
[`d675ab834b246d1fffdb8b4e7ee770738929533d`](https://github.com/lichess-org/mobile/tree/d675ab834b246d1fffdb8b4e7ee770738929533d).
The [file inventory](../lib/src/lichess/UPSTREAM.md) records exact sources,
adaptations, generated parts, dependencies and GPL attribution.

Native insertion, path lookup, common-prefix handling, deletion, promotion,
traversal and annotated PGN export replace `RecordedVariation`, `VariationTree`,
`PgnVariationExporter` and the recursive Review mutation implementation.
There is one editable tree. `ReviewLine` is a computed span of native branches
for the existing fixed move panes; it owns no moves or stored annotations and
implements no tree mutation, merge or serialization.

The full upstream immutable Riverpod views, client-engine/opening attachments,
variants/UI labels and general JSON converters are unused by these screens and
are excluded. Official Freezed generates equality/value storage for the three
required immutable types. Unused copyWith, JSON and callback-pattern APIs are
disabled through its supported configuration. They are not handwritten replacements.
A small metadata fix compares complete serialized PGN comments during native
merging, preserving distinct evaluation/clock-only comments with no prose.

Session construction runs the existing token validator and public native parser
once, then builds and validates the native tree directly from that parsed game.
The immutable position/SAN/UCI snapshots project those native branches;
there is no second parse/validation or separate mainline SAN replay. The shared
constructor also serves direct tree imports. Consolidating the remaining PGN
lexers is separate #320 work; no parser, cache or timeout change is bundled here.

## Retained behavior and source ownership

The existing board, fixed panes, move rows, Maia probability/score rows, split
arrows, engine/classification gates, orientation and e-board policy stay in place.
No whole upstream analysis screen or second game controller is added.

Imported human root prose is never removed by generated-note prefixes. The native root is the author-comment source on restore and Review return.
Played-PGN takeback descriptions are export-only projections, never fed back
into native author comments. Only the initial known header block is removed
from the temporary tail export, preserving header-looking human lines and blank
paragraphs. The one-time legacy converter removes only an exactly equal current
or historical generated description after recovering its full JSON tail/notes;
it never deletes prose by a prefix or parses prose as an alternate tree.

Native PGN reparsing reassigns duplicate-move IDs by sibling order. Wire
paths are arrays of child ordinals in that PGN order after promotion/deletion,
independent of the internal duplicate-ID codec. Live copies retain IDs
through corresponding-child traversal, so constructor paths still identify the
same annotations and clocks. Optional `currentPath` checkpoints restore exact
Review/Analysis selection; FEN remains the released-save fallback.

The pinned duplicate-ID encoder fails to decode the 26th identical sibling and
exceeds one UTF-16 unit at the 33rd. A reproduced promote/save/reopen selected a
different annotated sibling. The bounded adaptation preserves normal move IDs
and encodes a duplicate index plus both original move bytes into two
non-surrogate BMP units (U+0100–U+D7FF). It decodes the original pair exactly,
supports indices 1–184,900 (above the 20,000-node import limit), and rejects
higher indices without wrapping. The live native path API remains; persisted tree version 2 stores only ordinal
paths. Internal ID corrections therefore do not require a save migration.
This native format is unreleased; released beta 6 saves still use the
approved legacy conversion, so there is no compatibility reader for earlier
unreleased duplicate IDs.

Review checkpoints also retain the source's exact still-present played prefix in
`sourcePath`, as ordinals in the Review tree's PGN order. Explicit null means the
source context was deleted back to the root; a shorter path records a deleted
suffix. An absent legacy field infers only a unique SAN prefix. Source restoration
copies only the actual deleted suffix from the source game, inserts it through
native children and restores its played path; it never aliases another identical
SAN context or resurrects unrelated deleted alternatives.
The tree retains a native recorded-played path separately from its structural
first-child mainline. A takeback can leave editable first children beyond the
actual played endpoint. Appending those children never claims they were played. Structural promotion
retains the previous endpoint depth and cannot consume an unplayed tail.
Noneditable Game Review never changes its actual played path on promotion.
New move admission uses the same 20,000-node budget as import/copy, permitting
existing native children at capacity. Source suffix restoration also checks
the resulting actual node count before inserting anything.
Lichess's own analysis controller similarly records `gameMainlinePath` before
adding continuations and exposes `pathToLiveMove`.

D01 remains exact: tap steps a ply on the actual line and Back at a branch start
reaches its real parent. Hold Back escapes any nested side line to its outermost
recorded-line divergence; hold Forward advances one recorded-line ply from that
point and clamps at the endpoint. Mainline holds reach/reveal start/end; repeated
holds do not reset the board or restart engines. The recorded boundary also keeps
terminal unplayed tails out of the actual-game graph and PGN played line.

Review editor/Continue callbacks retain #332's captured source identity/date and
Back/Home ownership. Review gets its own tree snapshot. A child analysis cannot
mutate the source game. A continued game is archived independently before the
parent checkpoint returns. Home removing the source does not restore it.
Regular Game Review may edit its analysis tree without rewriting the source's
actual played moves; surviving annotations and alternatives still return to play.

## Approved saved-data conversion

On December 2, 2026, after reviewing actual 0/1/3-played-ply exports, the owner
selected **A: convert old JSON-only editable takeback tails once**. The owner also
requested the maintenance/retirement note in
[technical-debt issue #77](https://github.com/Dash1971/maia-chess-android-preview/issues/77).
D50 in the [owner register PR](https://github.com/Dash1971/maia-chess-android-preview/pull/328)
records that explicit choice. This approves no reset, dropped branches, indefinite
second model or promise to retain the reader forever.

Previously, a terminal unplayed continuation had readable PGN prose such as
`Unplayed takeback line after ply 1: ...`, while editable moves and structured
notes lived only in `variations` JSON. A terminal RAV has no played sibling.
Rebuilding just the old PGN loses those editable nodes. Extending its mainline
incorrectly marks them played. The committed synthetic fixtures reproduce the
old production exporter; they are not a survey of the owner's device records.

The bounded reader consumes old descriptor fields directly into native insertion.
It validates SAN, parent path, FEN, depth and move budget. Existing PGN nodes and
evals, quality NAGs 1–6, clocks and elapsed-time metadata are authoritative over
stale JSON on existing nodes. JSON-only human prose, diagrams, unknown commands
and general NAGs are merged without duplicating their human content; both legacy
`treeIsAuthoritative` values are covered. Missing native nodes recover all JSON
annotations. Equivalent authored prefixes merge natively; separate imported
same-move RAVs retain their original annotation contexts.
PGN parsing may normalize prose before a mainline move onto the adjacent root or
move comment; its structured text survives. The reader never parses the readable
`Unplayed takeback line` comment as an alternate chess language.

Conversion covers archived games, active games, standalone Analysis, Review and
its separate `activeGame`, and the existing drill checkpoint/ordinary-game path.
The repository converts only on actual active load, selected open or canonical
save, using its existing serial/atomic write/previous-checkpoint primitives.
Listing, hasCheckpoint, import fingerprints and future-format preflights never
rewrite records. Explicit read-only PGN export derives recovered annotations in
memory without changing the archive. History is frozen from the original source
before PGN normalization, including unknown or ambiguous dates. It preserves envelope identity, dates/history, actual played moves,
results and clocks. Successful conversion canonically reserializes ordinary-game
PGN so recovered RAV notes also reach completed-game and Recent export; it never
extends the actual played line. Conversion of nested payloads completes before any write.
An invalid or ambiguous archived record stays listed, is reported on selected
load and remains untouched. A known unconvertible active checkpoint instead
preserves verified byte-for-byte copies of every primary/previous/pending
file, with original identity and checksum metadata, before writing an active
Home tombstone. Older preference JSON is preserved verbatim before its active
key is removed. Recovery copying is idempotent; a failed copy leaves the active
original available for retry. This is opaque recovery storage, not a second
legacy tree or an alternate decoder. Unsupported future formats never enter
this path, including future data in another generation or nested payload.
Read-only listing, fingerprints and preflights never quarantine anything.
The [draft recovery export](SAVED_GAME_RECOVERY.md) exposes only completed,
verified batches through the existing document picker. No raw saved-game/PGN
content is written to diagnostics.

The canonical payload uses `schema: 2` and:

```json
{"tree":{"version":2,"pgn":"complete native editable PGN","playedPath":[0,1,0]}}
```

`pgn` on an ordinary game remains the actual played PGN, including its readable
terminal-tail description. The tree's PGN retains every editable node. Envelope
and history schemas remain version 1. The first native tree version 1 was never
published and is rejected rather than carrying an unreleased-ID reader.
Released schema 1 JSON descriptors still use the approved one-time conversion. New readers accept legacy payload schema 1
and native schema 2, and reject unsupported newer payload/tree formats before
writing or rotating any primary/previous/pending generation. Old readers at
published Preview `v2.7.0-beta.6` already reject explicit payload `schema != 1`.
Thus they preserve native records rather than ignoring their tree field.

Drill checkpoints also use type-specific `version: 3` once they contain native
state: the released preference-based drill reader checks that field, separately
from file payload schema. New drill readers accept old versions 1/2 and native 3.
Old apps cannot read native records; downgrades are not promised. Portable PGN
export remains available. Legacy selected FEN restoration keeps the existing
first-match behavior when repeated positions have no saved unique identity.

## Measured source size

These are the native-tree migration measurements at #337; subsequent parser
consolidation is measured separately in [the PGN port](PGN_PARSER_PORT.md).

Physical tracked Dart and app-production Kotlin lines against the corrected
#334/#332 parent `431d653`, including comments/blank lines and all existing
vendored/generated Dart. The six app notice/import lines around the actual
23-line upstream chess excerpt count as app-owned; the three-line test driver
counts with tests. These two category corrections leave total source and
changes for the same source pair unchanged from the earlier counting method.

| Category | Parent | Reviewed native tree | Change |
| --- | ---: | ---: | ---: |
| App-owned runtime Dart | 32,666 | 32,639 | -27 |
| Copied/adapted Dart, including existing chessground | 7,390 | 8,137 | +747 |
| Generated runtime Dart | 23,400 | 23,706 | +306 |
| **Total runtime Dart** | **63,456** | **64,482** | **+1,026** |
| App-owned runtime Kotlin | 2,868 | 2,909 | +41 |
| **Total runtime Dart + Kotlin** | **66,324** | **67,391** | **+1,067** |
| Dart tests/integration/driver | 47,780 | 50,851 | +3,071 |
| Dart tools/fixtures | 1,075 | 1,069 | -6 |

This is **not a net total-source reduction**. The native slice remains 747
copied/adapted lines and 224 official Freezed lines; 39 adapted lines are the
local duplicate-ID bug fix/formatting, not newly copied upstream code. The
additional 82 generated lines are the recovery proposal's localization output.
No future PGN/controller deletion is counted before it exists.

The one-time reader/conversion block is now 173 physical lines, excluding the
shared 12-line position helper; its exception is 11 lines. At `f21eef4` these
were 157 and eight lines. The 16 extra converter lines remove only exact
recovered generated descriptions, including the historical header-stripping
form. They preserve authored prefix-like prose and recovered node annotations.
The scoped one-time converter exceeded its initial 80–140-line estimate; it
still retains no second tree or runtime legacy model. Exact live/ordinal path
mapping and move admission are current-feature boundaries, separate from it.

The [draft active-recovery proposal](SAVED_GAME_RECOVERY.md) adds 215 maintained
runtime lines and 82 generated lines against `f21eef4`, separately measured
from the existing converter and from current-feature fixes. Its exclusive current maintained
conversion/recovery blocks are reader 173 + exception 11 + other recovery 212
= 396 lines. The 215 added recovery lines already include the exception's
three-line growth; the other 212 cover writer/bridge/export/UI. Generic existing
repository/schema infrastructure is included in the overall totals above.
This cost is part of the owner review in #77, not a claim that the entire
recovery proposal was already approved.

Native copy retains its existing PGN validation/snapshot boundary. A diagnostic
three-sample warmed profile measured 0.43–0.82 ms for two ordinary moves and
168.8–172.7 ms for the same moves with 1 MiB of human prose. Review export,
source annotation acceptance and source-game export have distinct snapshot
ownership, especially after source deletion; no cache or handwritten clone is
added. Large-comment copy cost remains a measured limitation, not a timing
assertion or an APK/device benchmark.

The new generator configuration is seven YAML lines. Dependency lock metadata,
synthetic JSON fixtures, documentation and the bundled GPL text are retained as
configuration/data/notices, not omitted executable source. Native application code
and shared Python/build/cleanup helpers are unchanged.

## Verification and maintenance

Tests cover copied mutable-tree operations, duplicate branches, castling path
normalization, nested hold destinations, played boundaries, annotated promote/
delete/merge and precise clocks. The independent python-chess fixture oracle
checks 32 trees through four round trips. Real-file conversion regressions cover
active/archive 0/1/3-ply tails, metadata/identity, nested source trees, idempotent
reads, invalid/ambiguous records, newer pending files and interrupted writes.
Existing Review, source/child handoff, takeback, PGN, drill and storage tests remain
required. Duplicate-ID tests check every index through 20,000, boundary capacity,
normal/promotion/drop base recovery, and real 26th/33rd annotated contexts through
promotion, deletion, copy and repeated disk save/reopen. Host tests are not APK,
physical-board or installed-device migration qualification.

Exact host results and source hashes belong in this PR's evidence. Native PGN
uses its own clock formatting (for example `.800` becomes `.8`); round-trip tests
assert exact millisecond values, including zero and hour boundaries.
The reader's actual maintained size and later retirement are reviewed under #77,
with affected records and failure handling considered before removing it.

This is a Preview application migration. Stable needs the coherent rules/tree/
handoff feature promotion and its own channel checks; copying only the generator
configuration would introduce unused infrastructure. Shared build/cleanup wrappers
are unchanged. This work authorizes no Stable publication or APK build.

The two-root recovery correction adds 17 app-maintained runtime lines (15 Dart,
two Kotlin) and no generated source to the recovery totals above; it only
exposes already-preserved drill data through the existing warning/picker/ZIP.
