# Chess libraries — Preview 2.7 upgrade

Draft source work for [#321](https://github.com/Dash1971/maia-chess-android-preview/issues/321),
stacked on [castling fix #326](https://github.com/Dash1971/maia-chess-android-preview/pull/326).
Not released. Integrated Android interaction checks remain required before acceptance.

## Primary sources and exact pins

The [Lichess reference pubspec](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/pubspec.yaml)
uses Chessground 11.1.0 and dartchess 0.15.0. Both packages support the existing
Dart/Flutter SDK; this work changes neither SDK nor build tools.

| Source inspected 2 December 2026 | Pin / official archive SHA-256 |
| --- | --- |
| [Chessground 11.1.0](https://pub.dev/packages/chessground/versions/11.1.0) | Tag v11.1.0 resolves to `6acd24eeec642c146a26b414ecb9211008ddf6a2`; archive `5e5dd75413f683c2969be9352f9874280f685e11fb850baf5b59f8b5b330ca32`. |
| [dartchess 0.15.0](https://pub.dev/packages/dartchess/versions/0.15.0) | Exact app/lockfile version; official archive `7f3a8bea6256441779718449f813a4f877592cc7186a938a16dca76a245e8dcd`. |

All vendored renderer source bytes match the pinned upstream Git blobs. The only
package manifest adaptation is the existing approved asset list; no behavioral
patch, compatibility adapter, second chess library or generated source is added.
The previous app dependency on `chess` remains for the separately scoped #316
migration, rather than being silently removed during a renderer upgrade.

## Upstream changes and retained behavior

[Chessground's changelog](https://github.com/lichess-org/flutter-chessground/blob/6acd24eeec642c146a26b414ecb9211008ddf6a2/CHANGELOG.md)
adds CustomShape, replaces BrightnessHueFilter with ColorAdjustFilter, applies
brightness/contrast/hue to the background and border rather than pieces/overlays,
and adds border radius/shadow handling. Maia does not use the renamed filter
class directly; all board filter settings remain at neutral defaults. Its board
controller, pointer gestures, promotion path and arrow-painter geometry are
unchanged between these renderer versions. Existing Maia arrow colors, fixed
shaft geometry and split agreement heads remain in the app overlays.

[dartchess's changelog](https://pub.dev/packages/dartchess/versions/0.15.0/changelog)
adds Zobrist hashes and explicit en-passant reporting modes. Unknown PGN comment
commands now live in `PgnComment.commands`, are absent from its visible `text`,
and round-trip through `makeComment`. Maia has no PgnComment consumers in this
source; its parser consolidation remains #320. No storage format or save-data
migration is introduced by this upgrade.

The full source diffs were inspected, including FEN, castling, en-passant and
PGN changes. Verification uses the existing gameplay/editor/analysis regressions
and #326's actual board-input cases, rather than new compatibility wrappers.

## Artwork and counterpart

The 792 approved asset files (6,622,164 bytes), 16 piece sets and bundled notices
are unchanged and also match the new tag. The new upstream Şahî Ivory Brown set
is excluded pending a separate provenance/rights review. Existing excluded sets
remain absent from source packaging and selectors. The exact source allowlist
and renderer hashes are in [board-style-assets.json](board-style-assets.json);
[board preferences](BOARD_PREFERENCES.md#asset-audit-and-packaging) describes the
mandatory packaged-APK form of the same check.

Stable's current renderer is 10.1.1 and dartchess 0.13.1. This application-library
upgrade is Preview-first for the separately authorized Stable 2.7 promotion;
no shared build, CI, verification or cleanup helper changes, so no tooling
companion is required. The feature-catalogue regression expects 25 excluded sets
here; Stable retains 24 with its older renderer. The guard implementation is
unchanged. Stable's release gates remain authoritative.

## Code and dependency counts

Counts cover production Dart in `lib/` and the vendored renderer, against #326's
`d22ddb9f80735554641990cbce998b0614e6e7ed`; generated localizations are separated.

| Category | Before | After | Delta |
| --- | ---: | ---: | ---: |
| App-owned Dart | 32,054 lines / 53 files | 32,054 / 53 | 0 |
| Copied upstream renderer | 7,134 lines / 26 files | 7,367 / 26 | +233 upstream lines |
| Generated localization Dart | 23,221 lines / 11 files | 23,221 / 11 | 0 |
| Total production Dart | 62,409 lines / 90 files | 62,642 / 90 | +233 |

The lockfile retains 69 packages: 12 direct runtime, three direct development
and 54 transitive. By source, these are 60 hosted, one path and eight SDK entries. Only Chessground and dartchess versions change;
no new app package is added. The vendored package still has three runtime
dependencies (`flutter`, `dartchess`, `meta`); its upstream-only development
`material_ui` declaration does not become an app dependency. This upgrade unlocks
later replacement of custom code; it does not itself claim a code-size reduction.

These are repository source counts, not a compiled-APK size measurement. External
dartchess package source is separate: 6,071 lines / 12 files at 0.13.1 versus
6,511 / 14 at 0.15.0, including its new Zobrist implementation/constants.
No package-source copy is added to this repository; runtime size awaits packaging.

## Verification

- Full default-flavor Flutter host suite: **2,669 passed**, two workers, 11m57s.
- Focused Preview host regressions: **355 passed**, including #326's castling
  gestures across live play/Review/drills, tap/drag/promotion, board preferences,
  editor/en-passant, premoves/terminal replies, analysis overlays and shared drills.
- Static analysis: no issues. **144 Python checks passed**, including source and
  synthetic-APK allowlist failures. Localization (556 messages × ten catalogs),
  pinned terminology and whitespace checks pass.
- All 26 vendored Dart files match upstream tag blobs; the arrow/circle painter
  implementations match the old renderer byte-for-byte. All app-owned Dart,
  generated localizations, approved artwork and eight bundled notices are unchanged.

These are host/source checks. Integrated Android interactions and the packaged-APK
allowlist check required by #321 remain pending, so keep the PR draft. No host
check substitutes for exact-source Android/release qualification. No APK is built
or published by this task.

Task-owned host intermediates, official package archives/source-review copies and
the temporary operator environment were removed with the checked cleanup helper
before PR handoff. Compact source/archive hashes, results and cleanup evidence
remain; shared SDK/pub caches, tracked assets and active source are preserved.
