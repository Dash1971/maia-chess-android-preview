# Lichess offline-core provenance

Plan: [Preview #327][plan]. Baseline: Lichess Mobile
[`d675ab834b246d1fffdb8b4e7ee770738929533d`][baseline]. The inventory records
only code actually imported; other planned ports are not claimed complete.

## Production inventory

The stateless clock display and two small standard-chess ports are inventoried
below. Existing Maia code outside this directory is not retroactively classified
as an upstream copy. No second countdown/controller or generated subsystem is imported.

As files land, keep upstream paths/names under `lib/src/lichess/` (for example,
upstream `lib/src/model/common/node.dart` becomes
`lib/src/lichess/model/common/node.dart`). Record each file below in the PR that
introduces or updates it:

| Local path | Kind | Upstream path / full commit / SHA-256 | Local changes, rationale and decision IDs | Dependencies / generated parts | Notices |
| --- | --- | --- | --- | --- | --- |
| `widgets/clock.dart` | adapted | [widgets/clock.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/widgets/clock.dart), full pin above; SHA-256 `f6e99d9880240aae635da18eedf7c4f9aa5baa8f7930af3e41bc2346328711ca` | `Clock`/`ClockStyle` only; adaptations below. Replaces GamePage's hard-coded clock tile/formatter while preserving the established player rows (D48). | Flutter Material; no generated source, timer or package dependency added. | Lichess contributors, GPL-3.0; [LICENSE](LICENSE), app third-party notice. |
| `model/common/chess.dart` | ported | [model/common/chess.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/common/chess.dart), full pin above; SHA-256 `06f32c7926b818989fed7b624ae5b38fdef75b91475ae11a9d5c67014ad346eb` | Immutable Position, legal moves and SAN pattern; small standard-UCI castling/promotion boundary for Maia's model and saved/engine UCI (model vocabulary contract). Retains the approved king-onto-rook gesture normalization and existing layout (D48); removes the prior separate board-moves file and old rules dependency. No upstream Freezed model or serialization is copied. | `dartchess` only; no generated parts. | Lichess contributors, GPL-3.0; [pinned license][license], app third-party notice. |
| `model/offline_computer/offline_rules.dart` | ported | [offline_computer_game_controller.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/offline_computer/offline_computer_game_controller.dart), full pin above; SHA-256 `3119b3267491912b1a02a58b2f6e3c58dfe34804c7dc4e8e1ce0085c55aecfe5` | Pure adjudication boundary following `_applyMove`, `claimThreefoldDraw`, `_onFlag`; owner D47 corrects repetition identity and adds 50/75/fivefold thresholds, while D21 offers and side-specific timeout material remain. The existing single GamePage owns all modes. No controller/UI/dependency graph is copied. | `dartchess` only; no generated parts. | Lichess contributors, GPL-3.0; [pinned license][license], app third-party notice. |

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

### Clock source boundary and adaptations

All inputs below are from the same full baseline commit. The complete upstream
clock file (including the unused countdown builder) was also inspected at
`f480b38928103f3ba6d5679e34cf544093e42963`: byte-identical to the baseline.
The local file keeps the display algorithm and themed style structure; its
formatting follows this repository's formatter. It does not import a second
countdown/lifecycle implementation.

- Replace `material_ui`/app imports with Flutter Material and map upstream's
  semantic emergency red to Maia's theme `ColorScheme.error`. No theme framework
  or account settings controller is imported.
- Keep the existing player-row padding, 20-point bold main digits via two small
  style parameters. The widget retains upstream's scale-down, tabular digits,
  one-line display and maximum text scale 1.94. Overall row composition stays.
- Inline the upstream short-screen calculation and its two constants, and the
  display-only `ClockTenths` enum without online-account serialization.
- Guard paused hundredths with `showTenths`: upstream otherwise displays an
  extra hundredths digit even under the explicit Never setting. A regression
  verifies that Never actually hides fractional seconds.
- Expose the offline screen's 12.5% initial-time rule as a pure helper. Each drill
  side uses its own approved initial allowance, including Maia's extra 30s.
  Existing clock ticking, elapsed-time accounting, history and restoration stay
  owned by the shared GamePage logic. Its presentation refresh is 100 ms, matching
  pinned `model/common/local_game_clock.dart`, so displayed tenths do not skip.
  Elapsed time still comes from the existing watch; no pacing/increment rule changes.

| Supporting source slice | Full upstream file SHA-256 |
| --- | --- |
| `lib/src/constants.dart`: text-scale/bottom-bar/short-screen constants | `bf39386b4d054d3a407edfe17b990ee18a072c259c7f878084b40363cc29d04e` |
| `lib/src/utils/screen.dart`: `isShortVerticalScreen` calculation | `d813ef04e56fb70b1b6ab57b257c5a0d2c3654265c7ff5feffd0e2024fb78562` |
| `lib/src/model/account/account_pref_types.dart`: ClockTenths names/default | `d4bba1dfcb06413a734a9591d23aefe80da94cc81ebf376446103ceca3369036` |
| `lib/src/model/common/local_game_clock.dart`: 100 ms refresh reference only | `8585139f05b6abbf8306b959f5a8ef74bd06d3a47f8db2a243db12945bd001b1` |

The low-time call site is pinned at
[`offline_computer_game_screen.dart` lines 576–586](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/offline_computer/offline_computer_game_screen.dart#L576-L586).
New equivalent labels come from the recorded terminology catalog pin, by key.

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
