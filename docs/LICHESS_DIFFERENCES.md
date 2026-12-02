# Lichess baseline and retained Mobile Maia decisions

Maintained owner-decision register, established 2 December 2026. Read this before
porting Lichess behavior or replacing a local implementation. Later explicit
owner decisions supersede earlier entries; update this register in the same PR.
The [2.7 parity tracker][tracker] records unresolved gaps and implementation
evidence. An open issue, existing code or a passing test does not approve a
departure. This register does not claim every existing difference is intentional.

The behavior comparison currently uses [Lichess Mobile v0.31.10][upstream]. A PR
must pin the source it actually compares and follow the complete entry,
interaction and return/export/restore flow. Prefer the upstream implementation
where it supplies the needed behavior. Do not grow a second parser, tree or
gameplay loop to work around a gap without an explicit design decision.

## Current owner directions

- **Baseline, reaffirmed 2 December:** following Lichess was the original
  instruction, not a new product direction. Unjustified departures must converge;
  the deliberate improvements below must survive that work.
- **Saved data, 2 December:** alignment takes priority over keeping legacy saves
  alive. If it requires migration, dropping compatibility or resetting data,
  raise the concrete impact/options with the owner before choosing. Do not retain
  divergent architecture or add behavior workarounds solely for old saves. This
  is not blanket permission to erase data or silently change a storage contract.
- **Navigation, reaffirmed 2 December:** keep holding arrows to break out of
  variations and the established useful endpoint behavior. Do not replace it
  merely to match Lichess's hold-to-repeat button; [#318][hold] now records that
  constraint.

## Retained decisions

| ID | Retain | Purpose and decision basis | Behavior to protect during convergence |
| --- | --- | --- | --- |
| D01 | Hold-arrow variation escape and endpoint navigation | Explicit owner reaffirmation above; [#318][hold], earlier [#246][endpoints] and [#249][panes]. | In a side variation, hold Back returns to its first divergence from the actual mainline; hold Forward returns one mainline ply after that divergence, clamped at the end. Nested branches use the mainline divergence, not the immediate parent. Outside a side variation, holds reach/reveal the start/end. Repeated holds reveal the destination without resetting the board or restarting engines. |
| D02 | Fixed engine panes and independent move scrolling | Retained analysis layout, [#249][panes]; the owner reaffirms useful intentional navigation/layout improvements. | Move scrolling and destination reveal keep Stockfish/Maia output visible; preserve portrait, landscape/tablet, large-text and tab-return behavior. This does not approve unrelated custom tree/parser semantics. |
| D03 | Maia3 and Maia-specific analysis | Core Mobile Maia scope; [Maia history][maia-history], [optional score #186][score], [Brilly integration #273][brillies]. | Keep bundled offline Maia3, rating/history conditioning, dual Maia comparisons, raw probabilities and optional expected score (win + half draw). Preserve the selected classification algorithms and evidence; shared Lichess labels must not change their meaning. Current Lichess also has offline Maia, so that alone is not a claimed difference. |
| D04 | Optional multiple premoves and 100 ms penalty | Explicit requested extension [#8][premoves]. | Default: one premove, no fixed deduction. Preserve all four setting combinations, projected-board continuity, legality on execution, cancellation, promotion/castling and clock/increment/flag behavior. No premoves on physical boards. |
| D05 | Silent replay/analysis and independent feedback | Explicit feedback scope [#18][feedback-issue] and [sound contract][feedback]. | Browsing history, Review/Analysis, restores, reconnects and takebacks stay silent. Physical-board games suppress duplicate phone feedback. Keep the requested invalid-input event and independent sound/haptic preferences. |
| D06 | All-assistance-off meaning | Explicit [#216][assistance]. | Turning assistance off hides Maia as well as Stockfish answers/overlays. Independent visibility settings must preserve this contract; mistake-solving must hide all answer cues without overwriting preferences. |
| D07 | Electronic-board capabilities and exclusions | Owner support instructions and [support decision][boards]; [continuation #182][continuation]. | Retain supported Chessnut/Grand Kingdom flows, accepted Grand Kingdom status, current-session motor guards, standard setup, assisted promotion and phone recovery. Arbitrary-position continuation remains Chessnut-only. Pegasus stays withdrawn; copying upstream UI does not reopen its licensing decision. |
| D08 | Standard chess and offline scope | Explicit editor exclusions [#189][editor-scope]; approved offline mistake-review direction [#56][mistakes]. | No online Challenge-from-position or variant expansion is implied by parity work. Learn from your mistakes stays a mode of Review using local engines; its no-Masters/server lookup adaptation is explicit. That feature is approved direction, not yet implemented/released. |
| D09 | Licensed offline artwork selection | Existing [asset decision/allowlist][artwork] and owner instruction to preserve it. | Preserve approved board/piece sets and bundled notices when upgrading chessground. Do not package excluded assets by copying upstream wholesale. The System-colored board remains a separate contrast decision. |
| D10 | Approved scanner/drill additions and channel policy | [Scanner direction][scanner-direction], [Stable 2.7 scanner decision][scanner-stable], [drill contract][drills]. | Keep Home scanning as an additional entry into the shared editor flow and preserve its approved model/licensing basis. Drills reuse the normal GamePage, controls and clocks, including their chosen asymmetric time budgets. Respect separate Stable/Preview/Dev identities and qualification; approval is not publication. |

Regression anchors include `test/variation_navigation_test.dart`,
`test/history_navigation_test.dart`, `test/analysis_nested_scroll_test.dart`,
Maia encoding/history/classification tests, premove and clock tests,
`test/game_feedback_lifecycle_test.dart`, board/continuation policy tests and
Preview drill/scanner regressions. Preserve the behavior, not obsolete test
expectations for gaps being fixed. A test file is evidence, not decision authority.

## Unresolved differences are not exceptions

The [2.7 tracker][tracker] links Review handoffs, comments/NAG display, analysis
preferences, draw policy, library/rules/controller/tree/parser convergence,
engine-line interaction and clocks. [#314][chooser] and [#326][castling] are
draft fixes, not releases. Header framing/strict parsing still needs the #320
consolidation review; it is not permanently exempt because it exists today.
Proposed repeat navigation must respect D01. Architectural migrations must
surface saved-data choices under the owner direction above.

When a new difference is found, first identify its decision source here or in a
linked owner record. Without one, keep it unresolved and compare the full
upstream flow. Add a retained decision only after the owner chooses it, with the
date, purpose, affected flow/channels and regression evidence. Mark superseded
decisions explicitly; do not silently broaden an approval.

This file is shared between Stable and Preview. Keep it identical; feature and
publication status remain owned by each repository's channel/release documents.
The register follows [Mute Chess's owner-decision-record pattern][mute-records];
its product decisions do not transfer to Mobile Maia automatically.

[tracker]: https://github.com/Dash1971/maia-chess-android-preview/issues/324
[upstream]: https://github.com/lichess-org/mobile/tree/d675ab834b246d1fffdb8b4e7ee770738929533d
[hold]: https://github.com/Dash1971/maia-chess-android-preview/issues/318
[endpoints]: https://github.com/Dash1971/maia-chess-android-preview/pull/246
[panes]: https://github.com/Dash1971/maia-chess-android-preview/pull/249
[maia-history]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/MAIA_MOVE_HISTORY.md
[score]: https://github.com/Dash1971/maia-chess-android-preview/issues/186
[brillies]: https://github.com/Dash1971/maia-chess-android-preview/issues/273
[premoves]: https://github.com/Dash1971/maia-chess-android-preview/issues/8
[feedback-issue]: https://github.com/Dash1971/maia-chess-android-preview/issues/18
[feedback]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/game-feedback-reference.md
[assistance]: https://github.com/Dash1971/maia-chess-android-preview/issues/216
[boards]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/decisions/2026-11-22-electronic-board-support.md
[continuation]: https://github.com/Dash1971/maia-chess-android-preview/issues/182
[editor-scope]: https://github.com/Dash1971/maia-chess-android-preview/issues/189
[mistakes]: https://github.com/Dash1971/maia-chess-android-preview/issues/56
[artwork]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/BOARD_PREFERENCES.md
[scanner-direction]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/decisions/2026-11-23-open-board-scanner-direction.md
[scanner-stable]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/decisions/2026-11-30-board-scanner-stable.md
[drills]: https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/ENDGAME_DRILLS_27.md
[chooser]: https://github.com/Dash1971/maia-chess-android-preview/pull/314
[castling]: https://github.com/Dash1971/maia-chess-android-preview/pull/326
[mute-records]: https://github.com/Dash1971/mute-chess/blob/8ee7e970c44ab17876791972990179a8591facbf/docs/decisions/README.md
