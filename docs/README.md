# Documentation

Start with the [app README](../README.md), [Stable user guide](https://github.com/Dash1971/maia-chess-android/blob/main/docs/USER_GUIDE.md),
[privacy and permissions](../PRIVACY.md), and [download verification/troubleshooting](VERIFY_DOWNLOAD.md).

## Contributors and testers

- [Contributing](../CONTRIBUTING.md)
- [Private security reporting](../SECURITY.md)
- [Architecture, game ownership, clocks and handoffs](ARCHITECTURE.md)
- [Pinned upstream sources, adaptations and licenses](../lib/src/lichess/UPSTREAM.md)
- [Localization review](L10N_REVIEW.md) and [native chess-player review](NATIVE_REVIEW.md)
- [All-language translation scrub — 2 December 2026](TRANSLATION_SCRUB_2026_12_02.md)
- [Model provenance](../MODEL_PROVENANCE.md)
- [Testing Preview and promotion to Stable](TESTING_PREVIEW.md)
- [Feature coverage and canonical test suites](TEST_COVERAGE.md)

## Build and release

- [Channel status](BUILD_CHANNELS.md) and [Preview beta.7 qualification/cleanup](releases/preview-2.7.0-beta.7.md)
- [Release procedure](RELEASING.md)
- [Reproducible builds](../REPRODUCIBLE_BUILDS.md)
- [Shared process and ownership](SHARED_BUILD_PROCESS.md)
- [Operator test setup](RELEASE_TEST_SETUP.md)
- [Build storage and cleanup](BUILD_WORKSPACE.md)
- [Hardening tests](../tool/hardening/README.md) and [release verification](../tool/hardening/RELEASE_CHECKS.md)

## Feature and design references

- [2.7 Lichess parity findings and release acceptance](https://github.com/Dash1971/maia-chess-android-preview/issues/324)
- [Lichess baseline and retained owner decisions](LICHESS_DIFFERENCES.md)
- [Public PGN entry and resource boundaries](ARCHITECTURE.md#pgn-entry-and-resource-boundaries)
- [Home layout — published in Preview 2.7 beta.5](HOME_LAYOUT_27.md)

- [Endgame drills in Preview 2.7](ENDGAME_DRILLS_27.md)
- [Offline board scanning in Preview 2.7](BOARD_SCANNER_27.md)
- [Lichess scanner implementation comparison and reference pin](BOARD_SCANNER_LICHESS_AUDIT.md)
- [Scanner licensing assessment for Stable 2.7](decisions/2026-11-30-board-scanner-stable.md)

- [Adaptive layouts for 2.6](ADAPTIVE_LAYOUTS_26.md)
- [Fixed engine analysis and independent moves for 2.6](ANALYSIS_SCROLL_26.md)
- [Board editor](BOARD_EDITOR.md)
- [Board preferences](BOARD_PREFERENCES.md)
- [CI artifact retention](CI_ARTIFACTS.md)
- [Continue from here on an electronic board](CONTINUATION_ELECTRONIC_BOARD.md)
- [Dev local diagnostics](DEV_DIAGNOSTICS.md)
- [Electronic-board testing](ELECTRONIC_BOARD_DEV.md)
- [Grand Kingdom support and testing](ELECTRONIC_BOARD_GRAND_KINGDOM_26.md)
- [Native electronic-board protocol evidence](ELECTRONIC_BOARD_NATIVE_PROTOCOL.md)
- [Lichess terminology baseline — 2026-10-06](LICHESS_TERMINOLOGY.md)
- [Maia move-history input](MAIA_MOVE_HISTORY.md)
- [Optional Maia score](MAIA_SCORE.md)
- [Saved analysis in PGN](PGN_ANALYSIS.md)
- [Readable imported PGN annotations — draft](ARCHITECTURE.md#imported-annotations-and-engine-actions)
- [Review editor and continuation handoffs — draft](ARCHITECTURE.md#native-tree-and-analysis-handoffs)
- [Lichess clock display and tenths setting — draft](ARCHITECTURE.md#clock-accounting-and-display)
- [Open Brilly Finder integration for 2.7](OPEN_BRILLY_FINDER_27.md)
- [PGN import and export](RECENT_GAMES_PGN_EXPORT.md)
- [Opt-in Maia sampling data](SAMPLING_DATA.md)
- [Game sound and haptic reference](game-feedback-reference.md)
- [Saved-game history and compatibility contract](session-storage.md)

## Records

- [Release records](releases/README.md)
- [Historical audits, verification, decisions and proposals](history/README.md)

Convergence source records live in the inventory and owner register above; old
contract-document paths preserve links to their canonical sections and snapshots.
