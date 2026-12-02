# Lichess offline-core provenance

Plan: [Preview #327][plan]. Baseline: Lichess Mobile
[`d675ab834b246d1fffdb8b4e7ee770738929533d`][baseline]. The inventory records
only code actually imported; other planned ports are not claimed complete.

## Production inventory

The standard-chess ports use immutable dartchess directly. The parser row has its own dartchess pin/license, independently of the Lichess Mobile baseline. The mutable node
tree and required path/move value types are also imported below. Existing Maia
code outside this directory is not retroactively classified as upstream code.
No upstream controller, Riverpod UI view or storage framework is imported.

As files land, keep upstream paths/names under `lib/src/lichess/` (for example,
upstream `lib/src/model/common/node.dart` becomes
`lib/src/lichess/model/common/node.dart`). Record each file below in the PR that
introduces or updates it:

| Local path | Kind | Upstream path / full commit / SHA-256 | Local changes, rationale and decision IDs | Dependencies / generated parts | Notices |
| --- | --- | --- | --- | --- | --- |
| `model/common/chess.dart` | ported | [model/common/chess.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/chess.dart), full pin above; SHA-256 `06f32c7926b818989fed7b624ae5b38fdef75b91475ae11a9d5c67014ad346eb` | Immutable Position, legal moves and SAN pattern; small standard-UCI castling/promotion boundary for Maia's model and saved/engine UCI (model vocabulary contract). Retains the approved king-onto-rook gesture normalization and existing layout (D48); removes the prior separate board-moves file and old rules dependency. No upstream Freezed model or serialization is copied. | `dartchess` only; no generated parts. | Lichess contributors, GPL-3.0; [pinned license][license], app third-party notice. |
| `model/offline_computer/offline_rules.dart` | ported | [offline_computer_game_controller.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/offline_computer/offline_computer_game_controller.dart), full pin above; SHA-256 `3119b3267491912b1a02a58b2f6e3c58dfe34804c7dc4e8e1ce0085c55aecfe5` | Pure adjudication boundary following `_applyMove`, `claimThreefoldDraw`, `_onFlag`; owner D47 corrects repetition identity and adds 50/75/fivefold thresholds, while D21 offers and side-specific timeout material remain. The existing single GamePage owns all modes. No controller/UI/dependency graph is copied. | `dartchess` only; no generated parts. | Lichess contributors, GPL-3.0; [pinned license][license], app third-party notice. |
| `model/common/node.dart` | adapted | [model/common/node.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/node.dart), full pin above; SHA-256 `5a07319c3efa9de2cc23195eb2cca17c0d87d9d34a912fe9b5c832b58e976b76` | Retains mutable tree/path insertion, traversal, normalization, deletion, promotion and annotated PGN export. Removes unused ViewNode/ViewRoot/ViewBranch/PgnTreeNotifier and makeLinePgn APIs; removes client eval/opening fields, attachments and live-eval injection into recorded PGN (D15 recorded-analysis semantics). Invalid-move diagnostics omit game content. Metadata-only comments merge by complete native makeComment value, preserving different eval/clock tags rather than conflating null prose. Reproduced upstream addChild sparse-ID collision after middle-duplicate deletion: retry the existing native disambiguator until its ID is unused, preserving distinct annotations and source restoration. Imports/header/format adjusted. Existing panes and D01/D48 remain; native recorded-path boundary and D50 conversion are small Maia code outside this directory. | `dartchess`, `collection`, `fast_immutable_collections`, `logging`; local `uci.dart` and `san_move.dart`. No generated node view. | Lichess contributors, GPL-3.0; bundled `LICENSE`, third-party notice and About registration. |
| `model/common/uci.dart` | adapted | [model/common/uci.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/uci.dart), full pin above; SHA-256 `3bae315c7f6829de013bba209d157871cc6fb47c294c11cb07b1e505849772da` | Native pair encoding, duplicate disambiguation and path operations retained. Local imports/header/format; unused JSON factories and copyWith/map/when generation disabled through supported Freezed options. Pair's concise toString is retained. Persistence stores path.value, not a second JSON value-object schema. | `dartchess`, `freezed_annotation`, local native node/move types; generated `uci.freezed.dart`. | Same bundled GPL-3.0 attribution. |
| `model/common/san_move.dart` | adapted slice | [model/common/chess.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/chess.dart), full pin above; SHA-256 `06f32c7926b818989fed7b624ae5b38fdef75b91475ae11a9d5c67014ad346eb` | Only SanMove, UCIMove alias and kingTakesRookCastles constant are copied. File/part renamed to preserve #316's small existing chess boundary. Variant-dependent methods, general converters, opening/variant/UI/Pick types are unused and excluded. No normalization shim replaces native tree behavior. Supported Freezed options disable unused copyWith/JSON/map/when APIs. | `dartchess`, `freezed_annotation`; generated `san_move.freezed.dart`. | Same bundled GPL-3.0 attribution. |
| `model/common/{uci,san_move}.freezed.dart` | generated | Inputs are the two adapted files above, not copied upstream generated output. | Official Freezed 4.0.3 output; 224 physical lines combined. No handwritten immutable model or edited generated algorithm. build.yaml limits generation to those inputs. | `build_runner` 2.17.1, `freezed` 4.0.3, `freezed_annotation` 3.1.0, shared Dart 3.13.7. Reproduce with `flutter pub get --offline --enforce-lockfile` and `flutter pub run build_runner build` using the shared SDK/workspace procedure. | Same source provenance; generated-file markers preserved. |
| `model/common/pgn.dart` | adapted parser slice + app wrapper | [dartchess `lib/src/pgn.dart`](https://github.com/lichess-org/dartchess/blob/a95e0bc430e81e352bd368eb105838278f313515/lib/src/pgn.dart), **v0.15.0**, commit `a95e0bc430e81e352bd368eb105838278f313515`; full-file SHA-256 `7e4fe80dbea08768dd4960f3dc8047f0359d058700cb79fada6a4d78c9b05102`; private source spans L688–698 and L738–971 | Native parser frames/state/token/comment/NAG semantics and native PgnGame/PgnNodeData outputs. Adds one-game visitor/raw spans, strict skipped-token/balance and 5MiB/64-depth/20k-move bounds, progress, no-move-node header mode, and fingerprint losslessness metadata. Removes unused chunk buffer; offset header matching avoids suffix allocation. Corrects the native draw-token trailing slash; `*` still preserves declared Result. Existing app scanners and raw fingerprint walk are deleted. No custom AST, schema or fallback public parser. Full adaptation/flow contract: [PGN parser port](../../../docs/PGN_PARSER_PORT.md). | Dart `convert` and existing `dartchess0.15.0`; no generated files/new packages. First48 lines are app-owned wrapper/bounds, remaining341 adapted native lines (including local changes); both counted explicitly. | Independently verified [dartchess license](https://github.com/lichess-org/dartchess/blob/a95e0bc430e81e352bd368eb105838278f313515/LICENSE), GPL-3.0, blob `f288702d2fa16d3cdf0035b15a9fcbc552cd88e7`; bytes equal bundled `LICENSE`. dartchess contributors; notice/About registration. |

### Mutable-tree slice and validation

Direct graph: Node → dartchess/collection/FIC/logging + UCI/SanMove;
UCI → dartchess/Freezed + Node/SanMove; SanMove → dartchess/Freezed.
There is no copied eval.dart, opening/variant/UI-common graph, Firebase, Riverpod,
or JSON serializer. The three immutable value types still use official Freezed.

Pinned upstream mutable-tree tests are retained, including duplicate sidelines,
promotion/deletion and standard castling normalization. ViewNode and makeLinePgn
tests are excluded with their unused APIs; live client-eval merge coverage is
replaced by native recorded-PGN eval/clock/prose merge regressions. Two branchesOn
view assertions are omitted; updateAt/updateAll exercise collapse metadata in
place of unused client-eval attachments. Native annotations, played boundaries,
D01 and actual save/restore/handoff tests cover the Maia boundary separately.
See [the migration contract](../../../docs/NATIVE_MOVE_TREE.md).

Use **verbatim** for unchanged source bytes, **adapted** for a copied file with
small marked Maia changes, or **ported** for an implementation following the
upstream structure where its dependencies prevent a direct copy. Link the exact
upstream source and reviewable local diff; list every departure and its reason.
Keep the upstream copyright/license notices and record any relocated notice.
Identify direct dependencies and any generated parts, their source inputs and
generation command; distinguish generated output from maintained source.

Prefer a verbatim copy or a small port over another independent implementation.
Each migration must identify and remove the custom counterpart it replaces;
report maintained/generated/copied code separately so the maintenance reduction
is reviewable. Do not add a second controller, parser, tree or generic adapter
layer merely to preserve the old architecture. Follow [the parity decisions][parity]
and [owner-decision register PR #328][decisions], including retained navigation
and concrete saved-data choices, before implementing a migration. The plan does
not approve replacing hold-arrow variation escape or silently choosing migration,
dropped compatibility or a data reset.

### Explicit draw-policy adaptation

The pinned repetition condition compares only `board` and uses `== 3`; it is
not copied. D47 includes turn, castling and legally available en passant in
identity, retains eligibility at >=3, and uses mandatory fivefold/75-move endings
with mate precedence. Actual surviving played FENs supply occurrences; an
arbitrary starting FEN and Maia's neural-history prefix invent no earlier ones.
See [the migration contract](../../../docs/DARTCHESS_MIGRATION.md) for claim,
restore, UCI, probability and captured-order boundaries. These are small ports
by pattern rather than unmodified upstream files; no independent chess engine
or compatibility facade is retained.

## Licensing and dependency boundary

Lichess Mobile publishes [GPL-3.0 license terms at the pinned source][license].
Preserve applicable source notices and attribution when copying or adapting;
record the exact source/license for each file. Maia remains AGPL-3.0-only.
This code-tracking plan does not approve importing every upstream asset, model,
service or dependency. Maia's offline and channel policies still apply. #327
accepts small pure-Dart dependencies needed for verbatim copies; Riverpod is a
separate controller-design decision, not part of this groundwork.

## Release-cycle sync

Alongside each Preview release cycle's dependency review, resolve upstream main
to a full commit and compare **every inventoried file** with its recorded source.
Use dated primary-source links and a real diff, including relevant dependencies,
generated parts, licenses and tests. Record the inspected upstream commit,
changes taken or declined/deferred with reasons, local adaptations and validation
in the release evidence. Update inventory pins/hashes only for changes actually
applied. If the inventory is empty or a file is unchanged, say so explicitly;
neither observation proves uninspected offline-core features are aligned.

A Stable promotion verifies the carried sync evidence and reviews its own
inventory against current upstream alongside its dependency audit. Assess and
port applicable shared fixes with a linked companion PR. The initial manifest is
shared; later inventories may differ while feature promotions are pending.
Record those differences rather than claiming the channels run identical code.
Dev retains its existing lighter release procedure. These reviews do not replace
any exact-source, reproduction, signing, store or published-download gates.

## Bootstrap comparison — 2 December 2026 (UTC)

Inspected [upstream main `f480b38928103f3ba6d5679e34cf544093e42963`][observed],
resolved from GitHub's primary commit endpoint, and compared only
[`lib/src/model/common/node.dart` at the baseline][node-baseline] with
[that file at the observed main][node-observed]. Both UTF-8 responses are
25,744 bytes and byte-identical:

- SHA-256: `5a07319c3efa9de2cc23195eb2cca17c0d87d9d34a912fe9b5c832b58e976b76`
- Git blob SHA-1: `4f069206c5c879e9a25bc414f9991e976690decf`

Direct imports inspected: `collection`, `dartchess`,
`fast_immutable_collections`, `freezed_annotation`, `logging`, and upstream
`common/chess.dart`, `common/eval.dart`, `common/uci.dart`; generated part:
`node.freezed.dart`. This is not a transitive dependency or compatibility audit.
The pinned upstream `LICENSE` was also inspected for GPL-3.0 terms.

**Disposition:** no delta in this one file; no source, dependency or fix applied.
The planned import pin remains unchanged. This is a bounded bootstrap comparison,
not a completed offline-core sync, proof of feature parity or permission to merge
later migrations without their own review. Only source URLs, hashes and this
result are retained; no upstream checkout, model or source archive was created.

[plan]: https://github.com/Dash1971/maia-chess-android-preview/issues/327
[baseline]: https://github.com/lichess-org/mobile/tree/d675ab834b246d1fffdb8b4e7ee770738929533d
[parity]: https://github.com/Dash1971/maia-chess-android-preview/issues/324
[decisions]: https://github.com/Dash1971/maia-chess-android-preview/pull/328
[license]: https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/LICENSE
[observed]: https://github.com/lichess-org/mobile/commit/f480b38928103f3ba6d5679e34cf544093e42963
[node-baseline]: https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/node.dart
[node-observed]: https://github.com/lichess-org/mobile/blob/f480b38928103f3ba6d5679e34cf544093e42963/lib/src/model/common/node.dart
