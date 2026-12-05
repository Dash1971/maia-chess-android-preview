# Stable 2.7.0 release notes — draft

Carry these items into the Stable promotion PR and published release notes.
This is a planning record, not a published release.

- Preview beta.7 Lichess alignment: updated renderer/rules packages, shared game/clock owner, explicit draw claims, native variations, PGN chooser/annotations, engine-line first-move taps and Review/editor/continuation handoffs. Preserve the owner decision register and supported-save conversion/recovery boundaries.

- Offline board scanning with Open Board Scanner, on the [documented licensing basis](../decisions/2026-11-30-board-scanner-stable.md).
  Published Preview beta.6 adds actual processing stages, content-free local
  timings and Lichess-compatible editor settings, viewing side, analysis handoff,
  gallery, error and Back behavior after a scan. PR feedback also corrects busy
  re-entry messaging, stops dismissed polling and normalizes en passant for
  analysis/play while preserving Copy/Share metadata;
  see [scanner progress](../BOARD_SCANNER_27.md#progress-and-local-diagnostics--draft-follow-up).
- Redesigned Home with direct drill/scanner shortcuts, clearer board connection
  controls and layouts for phones and tablets. Preview beta.6 adds one-tap
  return to on-screen play from Home after a board disconnects.
- Reset drill settings without losing games or resumable attempts; protect drill
  result actions from accidental taps.
- Endgame practice with sixteen drills, technique tips, faster default clocks,
  and a return-to-menu option.
- Fix human move timing to follow Lichess time-control ranges in regular games
  and endgame drills, including custom time controls.

Implemented in [Preview PR #290](https://github.com/Dash1971/maia-chess-android-preview/pull/290).
The previous helper matched only a few exact presets, so other bullet and blitz
controls could receive slower pacing. Both modes now select pacing from Maia's
initial seconds + 40 × increment: below 180 uses bullet pacing; 180–479 uses
blitz pacing. Longer controls and Unlimited retain the existing default.

This is a regular-game bug fix as well as a drill improvement. Keep that scope
explicit when preparing Stable 2.7 notes. Preview beta.1 and Stable 2.6.0 do not
contain this fix. See the [drill timing reference](../ENDGAME_DRILLS_27.md).

Published for testing in [Preview 2.7.0-beta.9](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.9); still awaiting separate Stable promotion.

Preview beta.8 also qualifies legacy JSON takeback repairs, save/recovery handling, PGN collections, Analysis editing/navigation, board error recovery and gameplay/UI fixes from #363, #365 and #374–#379. Carry these reviewed Preview fixes through the planned promotion; this document does not publish Stable.

Preview beta.9 additionally publishes the reviewed #403 batch: Home-first startup/Recent interrupted games, memory-only Analysis, content-only Review saves, imported-game Review/identity, Lichess focus handling, editor en passant selection and best-effort ordinary exits after write failure. Existing beta.8 Analysis state is intentionally dropped without conversion. External PGN VIEW/SEND intake is removed; in-app imports remain. Carry these app changes through the planned Stable promotion rather than duplicate parallel app PRs.
