# One local game controller

Local controller extraction for issue322. This document describes implemented
source; it does not claim publication, final CI qualification or a code reduction.

The comparison uses Lichess Mobile
`d675ab834b246d1fffdb8b4e7ee770738929533d`. Exact upstream paths, hashes,
dependencies and notices are in [the inventory](../lib/src/lichess/UPSTREAM.md).
`lib/src/game_controller.dart` and its command/board/reset/drill parts are local
Maia ChangeNotifier code, not a copied or ported Lichess controller. The upstream
[offline controller](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/offline_computer/offline_computer_game_controller.dart)
(SHA-256 `3119b3267491912b1a02a58b2f6e3c58dfe34804c7dc4e8e1ce0085c55aecfe5`)
is retained as behavior-reference evidence. LocalGameClock is the actual
app-maintained port; it preserves the upstream kernel described below. All these
files remain in the maintained totals, regardless of directory or category.

## State and lifetime

One GameController owns one NativeTree, its actual playedPath, active clock,
Maia requests, result, physical-board lease/protocol and game repository work.
Normal games and endgame drills use that same owner. GamePage renders state and
owns Flutter observation, Chessground gestures/projection, feedback presentation,
preferences/forms, routes/dialogs and the distinct Review route checkpoint.

SAN/UCI/FEN arrays and clockHistory are derived views at external boundaries.
They are not parallel mutable game state. Native node localClockCheckpoint is
absent, explicit unknown or an exact paired reading, including arbitrary-FEN
root. Imported PGN clock comments remain authoritative for PGN export and never
synthesize local pairs. Native copy and annotation/source return transfer exact
node metadata and the exact source played path, including duplicate contexts.

Takeback strips clock tags directly from the native ordinary/starting comment
lists. It retains the existing `makeComment` → clock-tag regex → trim/filter →
`PgnComment.fromPgn` normalization, including malformed clock-like commands.
Prose, other embedded commands and NAGs remain; emptied comment lists become
null, and abandoned local paired checkpoints are cleared.

The controller owns stale request/generation, connection/session/motor delivery
and physical confirmation guards. A committed physical human move releases its
input transaction before awaiting a check beep; backgrounding during that await
cannot leave the next input blocked. Route return requeues pending reset only;
foreground return requeues an active board position. Those different predicates
remain in controller visibility entrypoints. Flutter and wake-lock observation
stay in the page.

## Actual upstream flow and adaptations

| Upstream source | Implemented boundary |
| --- | --- |
| startNewGame259–276 installs clock only; screen FocusDetector returns through resumeClock174–179, which refuses a one-step/root game | Ordinary first move is free and gets no increment, including custom-FEN continuation and zero-move saved games. No normal ever-started wire key or old-watch reader. |
| LocalGameClock51–68 flushes Duration elapsed and resets the same stopwatch on 100 ms ticks; switchSide86–111 flushes before increment/handoff; pause118–124 flushes before stopping | Retain that actual accounting kernel with ClockSnapshot/ValueNotifier instead of Riverpod/Freezed. Fractional remainders survive flushes. Flags discovered during pause are adjudicated. Tick notifications reach clock widgets, not game/board listeners. |
| onMove114–116 adds increment only when the clock was already active | D10 drills retain free first-human inspection plus the explicitly configured first increment and Maia's asymmetric allowance. Existing drill activation survives pause/recovery/root undo. |
| Upstream has no premoves in this screen | D04 retains the optional fixed100 ms charge, applied before flag adjudication; prior tick charges since the turn/resume baseline are replaced using one runtime Duration accumulator. Already flagged clocks cannot revive. Penalty-off uses ordinary elapsed time. |
| takeback724–750 retains current live time and switches active side without increment | Live takeback refunds neither elapsed time nor increments. Intentional pause is preserved when the clock is inactive. A successful public takeback that clears a Maia failure invokes guarded resume; manual drill Resume, route/lifecycle, Settings/Review and ending guards still apply. Active in-session root undo remains active; a later ordinary zero-move resume follows the upstream root guard. Historical local pairs remain available for Review/PGN, not live refunds. |
| applyMove311–325 commits the clock before storing a step | Commit must succeed before native playedPath changes. An expired takeback is rejected before truncating the position, and the outer public command preserves the timeout status. Natural endings freeze the post-increment pair without charging the next side. |
| Upstream board-only repetition equality and unconditional timeout loss | D47 retains full native identity, current-position claims, mandatory fivefold/150 halfmoves, mate precedence and side-specific timeout material; D21 offers remain. No copied repetition bug. |
| Upstream engine/storage/online service graph | Existing bundled Maia model, rating/history/sampling/pacing/capture, SessionRepository and board leases are the concrete boundaries. Cloud/auth/practice/hints/opponent selection and upstream storage/provider framework are omitted. |

Complete pinned UI comparison: the screen153–179 restores a saved played game
and saves on foreground loss; screen232–244 FocusDetector invokes suspend/resume;
screen364–367 Takeback is direct, not a popup command. The normal menu and Flip
keep clocks running. D10 reviewed drill scope specifically requires menus to
pause clocks. The drill-only menu suspension invalidates pending inference and
resumes only the same previously running attempt in live play. An already
paused failure, Settings/Review, backgrounding, exit and a replacement attempt
cannot be resumed by the menu's completion.

NativeTree's actual 20,000-node admission check runs before clock handoff and
path mutation. Existing annotated children remain playable at capacity. A new
human move is rejected with existing invalid-action feedback and board
restoration; a motor input receives a negative acknowledgment before any motor
command. A rejected Maia proposal records a sanitized `tree-limit` capture/error
and uses the existing recoverable Retry state, with no stuck inference spinner.
Native elapsed time still runs during inference: a flag discovered while
pausing the rejected turn takes precedence over Retry. No clock increment,
move handoff, result or played position is fabricated by node rejection.

## Lifecycle and explicit drill Resume

The pinned FocusDetector81–85 charges ordinary time through temporary inactive
and hidden states; actual app-paused and full invisibility suspend the clock.
The existing PageRoute observation supplies the app's opaque route transitions;
no visibility package/framework is added. Feedback/input suppression remains
separate: inactive/hidden suppress feedback and board input without granting
free clock time. Normal passive menus remain nonopaque and keep clocks running. Physical-board
games remain untimed and suspend their existing delivery/input lifetime on
inactive independently of clock billing.

D10's reviewed drill scope requires real background return to stay paused.
One runtime controller latch blocks implicit foreground/menu/Review resume,
including before the first move. The existing localized Resume drill label is
reused as a small action in the current footer, in both existing layouts. An
explicit tap preserves exact remaining pairs and activation; pre-first-move
Resume returns to free inspection. Existing setup Resume starts a fresh route
owner as an explicit action. Foreground Retry/New position clears the latch at
command entry; a later background transition during asynchronous preparation
sets it again and completion cannot erase it. Finished games show no Resume,
and an existing inference failure retains Retry as its explicit recovery.
There is no new persisted key/schema or additional game/clock owner.

Already authorized premoves survive temporary inactive/hidden states when the
clock/game has not actually paused. The approved D04 behavior follows pinned
`widgets/board.dart`206–224 and active-game `game_body.dart`338–358: execute on a
legal opponent continuation, independent of temporary foreground state. The
pinned offline screen itself disables premoves; this is an explicit Maia
capability, not a claim about that screen. Fresh touch/physical input and feedback
remain suppressed while inactive. Real pause cancels queued intent, including
when a claim dialog had already paused the clock while preserving a premove.

## Decision evidence and saved data

No direct owner approval was found for ordinary pre-first-move charging or live
snapshot refunds. Existing code/tests and later implementation descriptions do
not establish approval. Issue9 requests historical Review display; issue10
requests PGN clock alignment and stripping abandoned move clocks. Neither
approves refunds. The [reviewed drill scope](https://github.com/Dash1971/maia-chess-android-preview/issues/285#issuecomment-7250859581)
explicitly forbids refunds and renewed inspection after root takeback, and
requires menu pauses. The owner baseline instruction therefore resolves these
implementation gaps toward the complete pinned flow and explicit drill scope.

Existing saved remaining pairs, per-ply pairs, PGN annotations, original identity
and dates remain. **All unfinished ordinary timed saves restore their recorded
remaining pair**, including previously unpaused saves. Process-dead wall time is
not charged. Old zero-move games keep that pair and their next first move is free
without increment. Previously recorded zero readings and completed outcomes stay
recorded; no time is reconstructed or backfilled. `savedAt` remains truthful UTC
snapshot metadata, independent of the played date. No save deletion/reset, extra
phase key or legacy accounting implementation is added. Root is tracking these
concrete old-save timing effects with the owner and issue77. Ordinary running
phase derives from the native root/played path; drill phase retains its existing
explicit field.

The historical snapshot-refund tests now assert honest metadata separately from
no-refund live readings. Deadline tests use already-played positions rather than
asserting a pre-first-move flag. Stopwatch fixtures implement elapsed, reset and
isRunning; production no longer preserves a per-turn factory call count.
The obsolete exporter-prose assertions now inspect the exact saved native tail,
notes/NAGs/clock stripping and actual played PGN endpoint.

## Retained wire projections and checked consumers

`snapshot()` still writes derived `positions` and `uciMoves` beside the canonical
native tree and played PGN. They are serialized snapshot projections, not
independently updated gameplay state. They remain in this PR for the current
verification/write contract: `tool/verify_release_upgrade.py`81–83 independently
checks PGN mainline/root against them, and existing Android integration tests
inspect those fields. This is not published downgrade support: old released
schema1 readers already reject native schema2 payloads.

The only app readers are EndgameDrillController's `moves`, `history` and `fen`
DTO getters. Current play/setup UI no longer calls them, but checked host APIs
still do: `endgame_drill_controller_test`, `endgame_drill_widget_test`,
`endgame_drill_render_test`, `drill_board_interaction_test`,
`drill_gamepage_parity_test`, `drill_review_boundary_test`,
`drill_result_dialog_test`, `drill_save_exit_test`, and
`game_clock_lifecycle_test`. They read the last saved/in-memory drill DTO, not
another editable game tree. Retain these checked callers for this bounded port.

A future coordinated cleanup can remove those getters and two writes. Any
change to existing saved-record handling needs an explicit owner decision; it
must update the shared upgrade verifier and
its Stable counterpart, the host/native fixtures and the canonical played-path
cross-check together; recomputing a tree/PGN separately on every DTO getter would
add unnecessary decoding. No new schema migration/decoder is introduced here,
and this retention is documented maintenance work for issue77, not a permanent
owner-approved architectural exception.

## Verification and counts

The review correction group covers clock fractions/deadlines, fixed-cost
boundaries, public undo/claim admission, native checkpoint/PGN metadata,
ordinary/drill first moves, no-refund undo, actual drill menu routes/stale work,
physical human check-alert lifecycle, startup/recovery and restored Review.
Exact commands, source heads, results and raw file/hash counts are retained in
`/private/tmp/maia-game-controller-evidence`; final qualification is reported
separately from earlier private checkpoints. No APK/model/toolchain download is
part of this controller task.

The frozen5697 candidate added516 maintained production Dart lines relative to
integration169eb43. The first review correction checkpoint bfb110d still had the same net516
line increase: actual clock/undo deletions were offset by the required drill menu
fix and ownership cleanup. Later lifecycle corrections are measured separately. All controller/clock lines count as app-maintained;
existing copied/adapted source, generated localization/Freezed and renderer code
are reported separately. This is not a completed shrink claim. Further concrete
removal must preserve the verified behavior and source ownership above. After merging foundation165f7d and the admission
correction f8bc014, the maintained/runtime increase is559 lines relative to that
foundation, with no generated/renderer delta from the controller. This remains
an intermediate comparison until the final foundation is frozen.


### Historical `09d6fd5` foundation comparison

Against review foundation `f56b4b6ec898882fc9dbb84cdc5cf1499c8f1c59`,
tracked production Dart under `lib/` and `third_party/chessground/lib/` changes as
follows. Counts are physical lines; tests/tools/assets/caches are excluded.

| Ownership | Foundation | Controller | Delta |
| --- | ---: | ---: | ---: |
| App-owned (excluding the two named ports) | 32,800 | 32,197 | -603 |
| Previously grouped controller/clock files (both maintained) | 0 | 1,147 | +1,147 |
| Existing copied/adapted runtime, including local node adjunct | 966 | 978 | +12 |
| Generated localization/Freezed | 23,873 | 23,873 | 0 |
| Renderer | 7,367 | 7,367 | 0 |
| Total runtime | 65,006 | 65,562 | +556 |

All app-owned and copied/adapted runtime above is included in the maintained
comparison: 33,766 → 34,322 lines, an increase of556 lines /20,074 bytes. Moving
commands out of GamePage is not reported as a net reduction. The removed parallel
move/FEN/clock-history arrays, duplicate position/result/header ownership and
page command orchestration are the concrete consolidation; no second controller
or provider framework is added.

### Ancestor limitation

Issue316 still has an unresolved standard-only castling boundary: dartchess can
accept nonstandard king/rook castling-right setups that Maia's standard model
and physical mapping do not support. The owner choice between rejecting these
setups and clearing unsupported rights remains pending, including its saved-data
impact. This controller does not introduce Chess960 support or a compatibility
reader. That ancestor/release limitation is separate from the controller's
source checks, and this draft does not authorize a release.


### Review correction: local provenance and failed-turn recovery

The `09d6fd5` source incorrectly described GameController as a port. [Review7358585496](https://github.com/Dash1971/maia-chess-android-preview/pull/341#issuecomment-7358585496)
corrected that claim: only LocalGameClock retains an upstream implementation
kernel. The local controller moved out of the Lichess namespace without hiding
its lines or rewriting historical exact-source evidence. Current raw inventories
classify that file as local and the clock as maintained port code.

Taking back after a real Maia failure now captures that failure before undo and
runs the existing guarded resume only after the played endpoint was shortened
and the failure cleared. A rejected undo or timeout cannot resume play. Ordinary
intentional pauses remain paused; backgrounded drills retain their explicit
Resume latch. Fresh, restored and tree-limit failures are covered through real
board input after the public Takeback action.


### Bounded page/controller coupling

The local controller and Page remain parts of the same Dart library. Rendering
reads and form preferences are not replaced with getter/setter wrappers. Live
Review transitions already use beginReview/endReview. Restored Review must hold
its guard before paused loading; abort cannot call endReview because that also
resumes and saves, while beginReview copies a live tree and updates capture.
The ordinary exit guard spans the Page-owned confirmation and recursive source
route callback; goHome performs repository work only after that confirmation.
The child's pop-time autosave barrier must precede restoration of the source.
Home Settings and premove controls are existing Page-owned forms, and the
ordinary storage warning is reset before a retry of UI initialization. No
existing command has identical effects for those writes. They remain explicit
bounded coupling for this extraction; new forwarding-only methods would hide
it without consolidating the transactions. This review adds no lifecycle or
preference behavior change for those paths.


### Qualified parent `5e85c3c` maintained totals

This retained historical table describes qualified controller parent
`5e85c3c2dfc48dbe9e78d15d158e7e4b22d88850`, against frozen review base
`2e8cd061cb4eff394b1532405f2443d4c0a73a8a`. Canonical physical source accounting
includes app-production Kotlin and Dart. Tests/tools/assets are excluded;
comments and blank lines count. These are parent counts, before the cleanup below.

| Category | Review base | Corrected controller | Delta |
| --- | ---: | ---: | ---: |
| app_dart, including 970 local GameController lines | 32,815 | 33,186 | +371 |
| app_kotlin | 2,909 | 2,909 | 0 |
| copied_adapted_core | 966 | 978 | +12 |
| maintained_upstream_clock_port | 0 | 177 | +177 |
| generated_dart | 23,873 | 23,873 | 0 |
| renderer | 7,367 | 7,367 | 0 |
| Total runtime | 67,930 | 68,490 | +560 |

The maintained app/core sum is 36,690 → 37,250 lines, an increase of 560 lines /
20,172 bytes. The local controller stays app-owned at either its old or new path;
relocation creates no reduction. The previous `09d6fd5` evidence and its historical
classification remain retained separately. The failed-turn undo correction and shared physical admission guard add four
lines to the previous 556-line maintained delta.

### Typed takeback-comment cleanup

Cleanup runtime source `045a966b9815936df6a9ed54a228e55866c7fc4d` removes
15 maintained Dart lines /500 bytes relative to that qualified parent, including
all helper changes. GameController is now 964 lines. App/core maintained runtime
is 37,235 lines and total runtime is 68,475; generated, renderer, copied-upstream
and Kotlin counts are unchanged. The cleanup adds 95 test lines, reported
separately rather than credited as a total-source reduction. The historical
parent qualification does not qualify a later app source for release.


Physical takeback restoration uses one shared Maia admission check. A failed-turn
undo still resumes the controller's paused state so later board confirmation can
continue, but no Maia request starts while the physical-restore latch is set.
This also holds across foreground/Review resume and Retry; the existing matched
position handler clears the latch before requesting the reply. Direct and
background/foreground mismatch-to-match regressions cover that sequence. The
existing disconnect/session/lease checks and motor takeback exclusion remain.
