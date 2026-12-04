# Architecture map

Most Flutter UI and session code shares one Dart library: `lib/main.dart` includes
`lib/src/` part files. The endgame position generator and Brilliant classifier
are independent pure-Dart libraries. Keep UI, game ownership and asynchronous
engine/storage work consistent across the shared parts.

| Area | Responsibility |
| --- | --- |
| `lib/main.dart` | App setup, routes, preferences and shared declarations. |
| `lib/src/play.dart` / `game_presentation.dart` | Game rendering, preferences/forms, Chessground gestures/projection, feedback/dialogs/routes, Flutter observation and the distinct Review route checkpoint. |
| `lib/src/game_controller.dart` / `game_controller_*.dart` | One app-maintained controller lifetime for normal/drill moves, canonical NativeTree/playedPath, outcomes, Maia requests, repository work, physical delivery and cancellation. Extensions share that same instance. |
| `lib/src/lichess/model/common/local_game_clock.dart` | Actual upstream Duration flush/reset clock kernel with one watch, separate clock-widget notifications and approved Maia clock adaptations. |
| `lib/src/endgame_drills.dart` / `endgame_drill_page.dart` | Drill setup/position preparation, goals/results and separate recovery envelope. Live gameplay and both clocks belong to the shared GameController. |
| `lib/src/endgame_positions.dart` / `endgame_seeds.dart` | Independent position generator and certified offline starting banks. |
| `lib/src/analysis_board.dart` / `lib/src/review.dart` | Position/variation analysis and full-game review. |
| `lib/src/board_editor.dart` | Manual placement/FEN editing and confirmed continuation. |
| `lib/src/session_model.dart` / repository/store parts | Saved-game/checkpoint serialization and recovery. |
| `lib/src/pgn_analysis.dart` | Portable PGN evaluation/NAG annotations, restoration and analysis-free exports. |
| `lib/src/chessnut.dart` / electronic-board parts | Connection ownership, board snapshots and game handoff. |

This map describes Preview 2.7 source and selected contracts. The [owner register](LICHESS_DIFFERENCES.md)
controls design choices; [UPSTREAM.md](../lib/src/lichess/UPSTREAM.md) owns exact
source hashes, adaptations, dependencies and notices. Preserve the current Maia
UI (D48); small appearance-preserving helpers do not authorize a Lichess screen
port. D58's active-checkpoint follow-up is merged through #359; beta.7 qualification and publication are complete; see [release evidence](releases/preview-2.7.0-beta.7.md). [Channel status](BUILD_CHANNELS.md) records publication separately.

Preview 2.7 loads a checksum-verified Open Brilly Finder model, then runs
feature extraction and tree inference in the cancellable classification isolate.
It reuses Stockfish root lines and the existing bounded annotation-confirmation
searches. [Integration contract and validation](OPEN_BRILLY_FINDER_27.md).

## Rules and model boundaries

Dartchess Position is the sole live rules model. Transitions are immutable;
SAN/UCI/FEN lists are detached projections for analysis, model input and storage,
not parallel mutable game state. Standard model/saved/physical UCI uses king
castling destinations; native moves may target the rook square. Legal promotion
and model-vocabulary entries appear once. D56 requires native stale-right
cleanup followed by rejection of effective nonstandard castling setups, with
originals preserved; selected reopening/export still rejects unsupported setups.
D58 frees only known unusable active checkpoints through the
[Recent-only boundary](session-storage.md#selected-recent-only-failure-recovery);
future formats retain rejection/no-write protection.

D47 allows current-position threefold/50-move claims, without intended-move or
arbiter UI. D59 automatically ends e-board games at threefold after normal
physical-move confirmation, including a restored position after reconnect.
Phone-only threefold and all 50-move claims remain unchanged; Maia does not claim.
A decline suppresses repeat prompts
while leaving the eligible menu action available. Claim dialogs pause clocks,
add no move/increment and resolve before queued premoves; physical Maia delivery
must be confirmed first. Mandatory fivefold/150 halfmoves ends play, with mate
precedence and the existing side-specific timeout-material rule. Repetition uses
actual surviving native positions, turn, castling and legal EP, excluding counters
and Maia's neural-history prefix. A standalone FEN invents no earlier history.
The #373 source correction names stalemate, insufficient material, 75-move and
fivefold endings in the status/result and PGN Termination header. It adds no draw
condition or change to claims. Home discards only a fresh ordinary game without any moves, retained branches,
notes or custom setup. Continuation/import/completed and recovery checkpoints
retain their existing handling. Existing Maia draw offers remain separate. The bounded old drill reader preserves
its recorded automatic endings and raw-EP identity; live games use D47/D59.

Legal enumeration may change; exact policy ties use lexical standard-model UCI.
Non-tied probability/sampling semantics remain. Historical captures replay their
recorded legal/weighted order and draw; missing tieBreak retains first-maximum
selection, while new traces mark canonical-model-uci. No old engine/order shim
ships. The independent rules oracle and frozen legacy trace remain test evidence.

## Game ownership and lifecycle

GameController is local Maia code. It owns the native tree/played endpoint,
result, clock, inference generation, storage work and physical-board lease.
GamePage owns rendering, form preferences, dialogs/routes, gestures and Flutter
observation. Its bounded private-flag coupling is not a second game state or a
claim that upstream's controller was copied. Only the clock kernel is ported.

Invalidate stale replies before changing game ownership. Check node admission
before clock handoff/tree mutation; existing children remain playable at capacity.
A rejected move creates no increment, move or result. Maia failure retains Retry;
a successful failure-clearing Takeback invokes guarded resume, while intentional
pause/manual drill Resume stays intact. Physical restoration blocks every Maia
request until the existing matched-position callback clears its latch. A committed
physical human move releases its input transaction before awaiting check feedback.
Existing motor/session/lease guards, untimed physical games and channel policy
remain; controlled transports do not establish new hardware acceptance.

## Native tree and analysis handoffs

One native Root owns moves/comments/NAGs and the recorded playedPath separately
from its structural first-child line. Editable takeback children do not become
played moves, graph points or live clocks. Promotion preserves endpoint depth;
noneditable Game Review never rewrites its actual played path. ReviewLine is a
computed branch span for the existing fixed panes, with no mutation/store of its
own. Copy retains live IDs and paired node clocks; persisted paths use sibling
ordinals, preserving duplicate annotated contexts through promotion/deletion.
The source's exact surviving anchor controls restoration of its actual suffix;
deleted unrelated alternatives must not reappear.

ReviewPage requires a stable detached NativeTree source and the native
(tree, currentPath, flipped) callback; no array-only runtime mode remains.
The owner derives checkpoint PGN and ordinal paths synchronously before awaiting
storage, so later tree changes cannot alter that checkpoint.

D01 remains: tap follows the actual parent/line; hold Back escapes nested lines
to the outermost played-line divergence, and hold Forward advances one played ply
from it. Mainline holds reveal endpoints. Repeated holds retain selection/engine
state. The native root owns author prose. Branches beyond the played endpoint
use neutral “Analysis after ply N” descriptions in played-PGN exports; these
projections never become native author comments. Historical takeback wording is
recognized only by the existing legacy cleanup; imported notes remain intact.

Review and Analysis share editor/Continue actions at the selected position and
orientation. Child analysis keeps the editor draft and source tree unchanged;
Back returns to that source. Direct continuation passes actual branch history;
after arbitrary editor edits only the edited FEN is known. Continuation uses
saved Play settings, not analysis ratings, and begins a new game identity/date/
clock/takeback boundary. Preceding positions are model context only.

A source suspends checkpoint notifications while its child owns the checkpoint.
Opening/canceling a continuation dialog writes nothing. Only confirmed startup
archives the source/creates the child identity. Back waits for pending startup,
freezes pop-time autosaves, archives the child and restores the complete source
envelope; failed startup remains backable. Home follows the source chain and
never resurrects a removed source or reuses a child's ID/date. Borrowed Chessnut
leases return to a surviving source; otherwise disconnect normally. Arbitrary
position board continuation stays Chessnut-only; Grand Kingdom's supported normal
play and Pegasus withdrawal are unchanged. Editor drafts/full route stacks are
not persisted; [storage](session-storage.md) defines the selected checkpoint scope.

## Imported annotations and engine actions

Render native root/branch introductions, move comments and nested prose without
waiting for an engine. Preserve original language, every grapheme, text scaling,
White/Black ordering, indentation and fixed panes; bound very large paragraphs
without discarding text. Clock/evaluation/diagram commands remain metadata.
Pinned NAG symbols accompany SAN; unknown codes stay in PGN without a symbol.
Do not duplicate imported quality symbols with restored classifications.
Reanalysis replaces only its established evaluation/quality annotations; human
prose/general NAGs remain. Analysis-free export changes the outgoing copy only.
Computed annotation updates validate a detached candidate, then atomically copy
only actual played root/node annotations, preserving live IDs, identity and clocks.

D06 hides computed Maia/Stockfish answers, including cached/late output. Imported
human comments/general NAGs remain readable. D55 taps only the first legal PV move
through the existing board/variation handler, with source/evaluator/path/FEN/
revision guards. It changes no line count, search budget, layout or engine setting.
No extra visibility controls, practice mode or rating explorer is introduced.
Selected Stockfish, primary Maia and secondary Maia requests run independently
with separate caches and cancellation scopes. Maia cache keys include full
history and Elo; source/path/revision guards still govern publication.

## Clock accounting and display

LocalGameClock retains upstream Duration elapsed flush/reset, one stopwatch and
100 ms updates. Fractional remainders survive; only clock listeners receive ticks.
Flags win before increment/move admission, including a flag found during pause.
Ordinary first moves (also arbitrary-FEN/zero-move restores) are free and receive
no increment. Drill inspection ends on the first legal player move and includes
its configured first increment; Maia receives the human allowance plus 30 seconds.
D04's optional premove penalty replaces this turn/resume interval's elapsed cost
with exactly 100 ms; penalty-off uses ordinary elapsed. A flagged clock cannot revive.

Live undo refunds neither elapsed time nor increments. Active in-session undo
to the root stays active; a later ordinary root resume follows the free-first
guard. Drill activation survives root undo/pause, without renewed inspection.
Historical paired readings remain exact or unknown; imported PGN clocks never invent local pairs. Natural
endings freeze the committed post-increment pair without charging the next side.
Restore unfinished games from their saved pair, without process-dead wall-time
charges or invented time; retain completed outcomes and truthful savedAt metadata.
The ordinary running phase derives from the played path, while drill activation
keeps its existing field. Derived positions/uciMoves still serve the shared upgrade
verifier and drill DTO tests; removing those writes needs coordinated verifier/
fixture changes in both channels, not a silent format change.

Normal inactive/hidden states suppress fresh input/feedback but keep time billing;
actual background/opaque route coverage pauses. Normal passive menus/Flip keep
clocks running. Drill menus pause and resume only that previously running attempt;
Settings/Review/failure/replacement/background cannot be resumed by a stale menu.
Real drill backgrounding latches explicit Resume, even before move one or during
preparation. Retry/New position clears it only at foreground command entry; later
backgrounding can set it again. Real pause cancels premoves; temporary inactive/
hidden states retain already-authorized intent while the game remains running.

Existing player rows keep theme colors and sizing. Low-time styling starts at
12.5% of each side's initial allowance, floored to seconds and clamped to 10–60 seconds.
Tenths persist independently: Never, below 10s (default), or Always below one hour.
Reset restores the default. Paused subsecond clocks show hundredths only when
fractions are enabled; every locale uses a period. Unknown history shows an em dash.

## PGN entry and resource boundaries

Use dartchess's public lazy-record/single-game APIs. An explicit Analysis import
opens one record directly or several in a chooser; invalid unselected moves do
not block another selection. Headerless metadata uses native SAN recognition;
headered records keep the lazy header-only path. Android VIEW/SEND requires
confirmation before importing any games into Recent. Error/cancel leaves the
active game and source route unchanged; Recent publication remains atomic.

Headerless no-move junk, result-only files and trailing site footers are not
games. Genuine headered empty/FEN games remain valid. Documents decode strict UTF-8 or BOM-marked UTF-16 LE/BE; unmarked text may
fall back to Windows-1252 for ANSI PGNs. Undefined bytes and binary controls
are rejected at import; existing saved readers gain no new NUL/control format
restriction.
Native grammar stays lenient for real games, including incomplete syntax.
Framing recovers later Event-tagged records after unclosed variations, keeps
fake headers inside comments, and assigns a newline-separated introduction to
its following game. All decisive and draw tokens supply missing Result metadata.
Raw source/ordered offsets remain unchanged; parsing alone normalizes newlines.

New PGN imports are limited to 5 MiB UTF-8, 2,000 plies on **each
root-to-leaf line**, 20,000 aggregate move nodes and variation nesting depth 64.
These apply to Recent/Analysis imports, pasted PGN and Android VIEW/SEND. After
review, the owner selected imports-only admission in [#371](https://github.com/Dash1971/maia-chess-android-preview/issues/371):
existing saves retain their prior 5 MiB/20,000-node/depth-64 reader limits and
long-game navigation behavior. No old-save cap, recovery marker or compatibility
reader is added. Live play and editing keep the existing depth/node bounds; the
2,000-ply limit is not imposed on continued games or old trees.
Imported records are limited to 20,000 comment/NAG tokens before native movetext
parsing; 1,000 genuine comments on one move remain supported. A conservative
budget of 128 Mi code units of estimated string-copy work bounds the native
parser's repeated remaining-line slices around brace comments, including
ignored-junk-separated floods. These are technical work budgets, not PGN grammar
restrictions or owner-selected numbers. Both raw import and canonical handoff
forms pass the same work admission before publication or a session is returned.
Native code owns SAN, comments, NAGs and ASTs; full AST allocation precedes
node/line checks, so this is not a phone-memory guarantee.

An imported unfinished game opens as a detached Review document, without live
Maia restore, result adjudication, side assignment or opening-time writes.
Continue playing uses the existing settings/board workflow at its recorded end
and starts a separate game. Explicit completed analysis can save annotations to
the imported archive while retaining ID, date, history and original duplicate
fingerprint. Ordinary unfinished Play games retain their resumable behavior.

Canonical duplicate comparison falls back to raw source for line/escape
comments, duplicate tags and conflicting Results. Comparison/listing never
rewrites stored games. Exact native sources, remaining upstream defects and
removal conditions live in UPSTREAM.

## Verification and source accounting

[Release procedures](RELEASING.md), [channel status](BUILD_CHANNELS.md), the
[storage contract](session-storage.md) and [native protocol](ELECTRONIC_BOARD_NATIVE_PROTOCOL.md)
remain authoritative. Source tests/renders are not installed upgrades, real flash
failure or physical-board qualification; accepted Grand Kingdom status is not
revoked by that limitation. Keep exact-head CI, failed/superseded runs and cleanup
proof separate. Historical tables live in the immutable source snapshots linked
by the old documentation paths; they do not qualify newer source or a release.

Count app-maintained/copied/generated production, tests and docs separately.
Moving a class, folding a document or changing a category is not itself runtime
reduction. All adapted/local ports still need maintenance. This consolidation
changes no runtime, tests, package pins, assets, tools or release/channel gates.

## Android bridges

All Kotlin files are under `android/app/src/main/kotlin/com/dash1971/maia_chess/`.

| File | Responsibility |
| --- | --- |
| [MainActivity.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/MainActivity.kt) | Activity lifecycle, MaiaEngine/ONNX inference, engine channel and document-method routing. |
| [ChessnutBridge.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/ChessnutBridge.kt) | Bluetooth discovery, permissions, connections, board I/O and events for supported boards. |
| [ElectronicBoardProtocol.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/ElectronicBoardProtocol.kt) | Board-family protocol parsing and channel support policy. |
| [PgnDocuments.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/PgnDocuments.kt) | PGN picker, scoped content-URI read/write and sharing. |
| [SamplingDocuments.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/SamplingDocuments.kt) | Sampling report/JSONL save and share requests. |
| [SamplingDocumentSnapshot.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/SamplingDocumentSnapshot.kt) | Temporary export snapshots surviving Activity recreation. |
| [SamplingShareFiles.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/SamplingShareFiles.kt) | Bounded temporary sampling share-file retention. |
| [SessionRecoveryPolicy.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/SessionRecoveryPolicy.kt) | Interpret Android process-exit reasons for recovery. |
| [SoundEffectBridge.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/SoundEffectBridge.kt) | SoundPool lifecycle and game sound-effect requests. |
| [DevDiagnostics.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/DevDiagnostics.kt) | Dev-only diagnostic method handling and local export. |
| [DevTraceStore.kt](../android/app/src/main/kotlin/com/dash1971/maia_chess/DevTraceStore.kt) | Dev-only bounded local trace storage. |

| Platform channel | Use |
| --- | --- |
| `maia_chess/engine` | Maia inference, PGN/sampling documents, recovery and diagnostics. |
| `maia_chess/chessnut` | Electronic-board commands. |
| `maia_chess/chessnut/events` | Electronic-board discovery, connection and position events. |
| `maia_chess/sound_effect` | Game sound effects. |

Stockfish runs through the pinned engine package. ONNX inference remains local.
Reject stale results at the owning controller/session; preserve lifecycle and
cancellation across asynchronous bridge calls. Dev diagnostic handlers remain
disabled outside Dev even though their source is present.

The [storage contract](session-storage.md) is authoritative before changing
saved games or recovery. [Native board protocol](ELECTRONIC_BOARD_NATIVE_PROTOCOL.md)
describes hardware boundaries; supported devices and release
status come from [channel status](BUILD_CHANNELS.md), not file names alone.

Tests live in `test/` (Dart/widget), `integration_test/` (installed app),
`android/native_test/` (native policies) and `tool/*_test.py` (release tooling).
Use [the testing guide](../tool/hardening/README.md) for commands. Controlled
transports and widget renders do not establish physical Bluetooth acceptance.
