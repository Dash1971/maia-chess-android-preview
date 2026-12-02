# Review position handoffs

Status: draft source work for [Preview #310](https://github.com/Dash1971/maia-chess-android-preview/issues/310),
stacked on [#314](https://github.com/Dash1971/maia-chess-android-preview/pull/314).
Not merged, released or promoted to Stable by this document.

Game Review and standalone/imported Analysis now use Review's same **Board Editor**
and **Continue from here** actions. The normal and restored Game Review constructors
supply their existing electronic-board transport. There is no second navigation
controller, game loop, editor or continuation dialog.

## Upstream comparison

The pinned reference is Lichess Mobile
[`d675ab834b246d1fffdb8b4e7ee770738929533d`](https://github.com/lichess-org/mobile/tree/d675ab834b246d1fffdb8b4e7ee770738929533d).

| Flow | Lichess reference | Maia handoff |
| --- | --- | --- |
| Analysis menu → editor | [Analysis menu](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/analysis/analysis_screen.dart#L660) passes current position FEN and point of view whenever computer analysis is allowed. | All Review entry paths expose the same action and pass the selected mainline/variation FEN and actual board orientation. |
| Editor draft → analysis → Back | [Editor action](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/board_editor/board_editor_screen.dart#L395) pushes analysis with editor orientation and PGN. Its [PGN getter](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/board_editor/board_editor_controller.dart#L339) uses the validated position's normalized FEN. | Reuse the existing editor validation/scanner handoff from #314. Push a separate Analysis Board, retain editor draft/tool/orientation on Back, then return to the unchanged original Review. Never replace the original game/tree with the edited position. |
| Analysis → Continue | The same analysis menu opens continuation for the current FEN; [editor continuation](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/view/board_editor/board_editor_screen.dart#L436) offers existing local game destinations. | Reuse Maia's existing side/Play-rating/time-control dialog, normal GamePage and board lease. Direct Review continuation passes the selected branch's history. After arbitrary editor changes, only the edited position is known; stale source history is not attached. |
| Back / Home | Child routes are pushed over their source; Back preserves the source route. | System Back from a continued game uses the existing leave confirmation, saves that child and returns to Review/editor. Explicit Home saves the child and invokes the source's existing Home action before removing the stack. Normal root-game Home/Recent-games behavior is unchanged. |

This ports the upstream **handoff pattern** into the existing Maia screens; no
upstream file is copied. Maia's offline destinations, standard-chess scope and
current-session ownership remain small adaptations. This does not claim full
editor UI, node-tree, PGN-parser or engine-settings parity.

## Decisions and ownership preserved

- Hold arrows still escape variations / reach and reveal endpoints, with Hold
  Forward one mainline ply past the outermost divergence. Fixed engine regions,
  source-colored split agreement arrows, classifications and silent review are
  unchanged. See the [owner-decision register work](https://github.com/Dash1971/maia-chess-android-preview/pull/328)
  and [#318 owner clarification](https://github.com/Dash1971/maia-chess-android-preview/issues/318).
- Child analysis inherits both Maia analysis ratings, effective history setting,
  Stockfish quality and engine boundaries. Editor view flip carries into child
  analysis; it changes neither piece coordinates nor side to move.
- Continuation defaults use saved **Play** rating/side/clock choices, independently
  of analysis ratings. Per-game overrides do not rewrite those preferences
  ([#43](https://github.com/Dash1971/maia-chess-android-preview/issues/43),
  [#67](https://github.com/Dash1971/maia-chess-android-preview/pull/67)).
  The new game begins its own PGN, date, clock and takeback boundary at the chosen
  position; its preceding positions are Maia model context only.
- Arbitrary-position electronic-board continuation remains Chessnut-only. The
  existing dialog retains borrowed-connection ownership, matching-piece setup,
  untimed board play and rejected Grand Kingdom/Pegasus continuation policy.
  Back restores a surviving source's board lease without disconnecting it; when
  no source owner remains, normal disconnect cleanup applies. Grand Kingdom's
  supported normal-game status is unchanged.
- Pending board gestures/promotion are reset on handoff; late source move callbacks
  cannot edit the covered Review. The source suspends its checkpoint notifications while a child owns the
  checkpoint. A small capture/restore operation retains the **existing complete
  envelope**, including ID/date, without a new persisted schema. Confirmed child
  analysis or game startup creates the new identity and archives the source.
  Opening or canceling the continuation dialog leaves the checkpoint and Recent
  games unchanged. Back waits for child initialization/storage to settle; a failed
  startup can return to the source. A leaving child suspends autosaves immediately,
  including lifecycle events during its Back animation. Drill preparation retains
  its existing Back-to-cancel behavior. Back archives any continued child game and
  restores the exact source envelope, preserving its PGN, annotations, tree and
  game identity.
- Source games therefore remain in Recent games even if the process stops in
  child analysis. As before, standalone analysis has one active analysis
  checkpoint; the editor draft and the full route stack are not persisted.
  No migration, compatibility drop, reset or new analysis-report store is added.
- Home removing the source never restores its checkpoint afterward. Before the
  original game's Home action writes/archives it, the original envelope is
  restored so the child ID/date cannot be reused for the original game. This also
  applies when a continued game opens its own Review/editor: Home follows the
  source chain instead of reviving a covered game. Future
  formats and failed archive/write operations retain their existing rejection and
  transactional guards.

## Verification and channel scope

The host regressions use actual Flutter widgets, real temporary session files and
deterministic engine output. They cover normal/completed/restored/detached Review,
mainline/nested positions, orientation and child edits, branch history and Play
settings, exact source-envelope restoration, separate continued-game archives,
Back/Home, process-background transitions, future formats and archive failure.
Review follow-ups also gate startup before/after identity creation and during
saving, cover failed startup and Home cancellation, verify unchanged Recent games
on dialog cancellation, and return simulated Chessnut input to the running source.
Existing editor/scanner, continuation/board-policy, navigation/layout, feedback,
PGN and saved-game suites provide related regression coverage.

Final counts and commands are recorded in the draft PR. Host results do not
qualify an Android APK, physical-board interaction, installed process-death or
signed upgrade/release. No APK build, merge or publication is included.

Stable currently has the missing Game Review handoffs too. This is a Preview app
change stacked on #314; it reaches Stable through separately reviewed app
promotion and qualification. No shared build/CI/verification/cleanup helper is
changed, so there is no tooling companion to port. Stable's release state remains
separate.
