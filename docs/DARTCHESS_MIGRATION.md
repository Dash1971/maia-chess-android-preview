# Standard chess through dartchess

Implementation under review for Preview; not a publication or Stable promotion.
The source baseline is library PR331, `df52ccdc6afa928f773a4990d12b1e9eef7be180`.
The scoped Lichess source inventory is [UPSTREAM.md](../lib/src/lichess/UPSTREAM.md).

`package:chess` is removed. Game, Review, analysis/PGN replay, openings, drills,
Maia policy masking and physical board inference use dartchess Position, SAN and
legal moves. GamePage remains the single normal/drill/e-board gameplay loop.
There is no mutable Chess facade, second persistent game framework or legacy
move-order generator. Position transitions are immutable. SAN, model UCI,
position history and clock snapshots are committed once for each played move.

## Claims and endings

The owner selected simple current-position claims plus mandatory draws in
[the policy discussion](https://github.com/Dash1971/maia-chess-android-preview/issues/313).
The human may claim a current threefold repetition or 50-move draw, including
immediately after their own move. Maia does not claim automatically. There is
no intended-next-move or arbiter UI. A compact choice uses the existing dialog
and game menu; the surrounding play layout is preserved.

Declining resumes play and leaves a claim available through the menu while the
position remains eligible. The prompt is suppressed while eligibility persists,
so repeated eligible positions do not interrupt every move. Clocks pause through
the existing pause mechanism; a claim adds no move or increment. Resolve a
claim or ending before executing queued premoves. A decline preserves queued
premoves and their existing zero/100 ms accounting. Physical Maia moves retain
their existing completion/confirmation step before a claim prompt.

Mandatory fivefold repetition or 150 halfmoves ends the game. Checkmate takes
precedence. A terminal starting FEN reaches the same result path before clocks
or inference start. Repetition uses board, turn, castling and legally available
EP, without move counters, and counts the surviving actual played path.
The rules take actual `Position` objects and use `zobristHash()` (legal EP by
default), so raw imported EP metadata cannot split one legal identity. Serialized
FENs are parsed at the current GamePage boundary; there is no parallel hash list.
The controller extraction will derive those positions directly from native nodes. Takeback
removes occurrences with the abandoned path. Maia's neural history prefix is not
repetition history. Existing draw offers (endgame eligibility/evaluation) and
side-specific timeout material remain separate and unchanged.

## Saved positions and model probabilities

No schema reset, blanket deletion or migration framework is introduced.
Unfinished records replay their actual PGN path and recompute endings and claims.
Explicitly completed records retain the recorded result while the existing
exporter still normalizes duplicate saved branches and preserves their notes.
Existing game identity, dates, raw imported PGN/FEN metadata and editable variation records are retained.
The version-1 drill reader preserves its historical automatic 100-halfmove and
threefold terminal results, including successful defending draws. This is a
bounded conversion path into the existing version-2 record, tracked with
[debt #77](https://github.com/Dash1971/maia-chess-android-preview/issues/77).
The removed chess 0.8.1 writer used raw FEN EP for repetition; only this reader
uses `zobristHash(mode: EnPassantMode.always)` while replaying. It rejects moves
after the historical terminal point, retains mate precedence and identity/date/
clock/annotation data, and does not invent a historical result from a new legal-EP
identity. Live and current-format games retain D47's claim/mandatory policy.
No old engine or persistent compatibility history is retained.

Canonical runtime Position FEN normalizes illegal/unavailable en passant; a
standalone FEN contributes one occurrence, without invented pre-FEN history.

Maia, Stockfish, saved UCI and physical-board boundaries use standard king
destinations for castling. Native dartchess/Chessground moves may use the rook's
square internally. Each legal promotion/model vocabulary entry appears once.
The upstream castling maps, UCI normalization, promotion predicate and EPD helper
are an exact excerpt in `lib/src/lichess/model/common/chess.dart` (lines 59–81 at
the pin). The small model/SAN helpers live separately in `lib/src/standard_chess.dart`;
Maia adjudication lives in `lib/src/offline_rules.dart`. Their ownership is not
misrepresented as copied Lichess code.

### Standard-only castling boundary

On December 3, 2026, the owner chose to reject unsupported castling setups and
preserve their original saved data ([issue #316](https://github.com/Dash1971/maia-chess-android-preview/issues/316)).
K/Q/k/q spelling alone is insufficient: dartchess also accepts Chess960 king/rook
homes with those letters. After native `Castles.fromSetup` normalization, every
**retained** right requires its king on e1/e8 and its rook on a1/h1/a8/h8 for that
side. For example, white b1/h1 + K and e1/g1 + K are rejected, as are the
queen-side and black equivalents. No-rights arbitrary positions remain allowed.
Impossible stale rights that native setup already removes, such as a missing
rook, keep the normal Lichess cleanup; this is not stricter raw-FEN validation.

The same small app-owned guard protects FEN/PGN import, full-FEN editor loading,
model encoding and physical legal-move inference. Continuation validates before
its board-selection dialog/lease, and direct Play validates before source-save
or new-identity writes, including unsupported history-prefix context. Rejection
uses the existing localized invalid-position message. Failed editor loads leave the current draft intact. Valid standard
castling UCI, legal-move enumeration and model probabilities are unchanged.

Known saved records receive a castling-only preflight before preference migration,
file rotation, replacement or deletion. A typed error propagates instead of
being treated as malformed/missing data; original bytes, dates, identities,
clocks and annotations stay untouched. Future-format guards retain precedence.
This reader inspects existing FEN-bearing fields and native single-game PGN
headers; header-looking human brace comments remain text. It does not rebuild records, clear rights, add a compatibility reader or reset data.
The old branch's validated Recent export also rejects these unsupported records;
it cannot export them through that normal path. The owner selected Recent-only recovery as a separate workstream; this
correction does not bypass unsupported setups or add opaque export.
No Stable port of the rules migration is implied: Stable retains its separate
published dependency/rules baseline pending the explicit Preview-to-Stable port.

Legal enumeration order changes. Exact policy ties use lexical standard model
UCI; no prior decision protected the old generator's arbitrary order. Per-UCI
raw softmax mass is independent of enumeration order. Non-tied policies preserve
retained probability order, unique argmax, nucleus membership and quantile
selection. Captured historical traces replay their recorded legal/weighted order
and draw; a missing `tieBreak` marker retains the recorded first-maximum argmax.
New traces mark `canonical-model-uci`. The frozen legacy trace fixture was
produced from the exact old sampler at the source baseline and reuses the
existing Qf5 tensors by hash; no old engine or compatibility sampler ships.

## Verification scope

The independent 256-position chess oracle compares full legal standard-UCI sets,
SAN, intrinsic endings and successors. Expected full legal successor FENs are
stored directly from python-chess alongside its raw FEN expectations. The test
compares native `fen` and `epSquareOf(always/legal)` with those independent values;
it never normalizes the expected result through dartchess. The generator's new
field leaves every original row, move, token and vocabulary value unchanged. The read-only
old/new probe found enumeration-order changes in 251 positions, all-zero first
argmax changes in 249, and 17 textual successor-FEN differences. Maximum raw
per-UCI probability delta was 2.220446049250313e-16. Across 5,080 non-tied
sampling configurations and 25,400 quantile draws, retained order, unique
argmax, playing chances and selected moves were unchanged (maximum delta 0).
Compact probe evidence is retained with the task audit, not bundled as a
research dataset in application source.

Changed behavior has bounded rules and gameplay regressions for claims,
mandatory endings, premoves, restore and preserved offers/timeout behavior.
Additional review regressions exercise actual gameplay through castling-rights
loss, a capturable EP double push, takeback/replay occurrence removal, and all
four king-on-rook castles through Maia sampling and saved-game reopening. The
version-1 reader tests cover completed 50-move/threefold draws, mate precedence,
raw-EP historical identity, and rejection of moves after a terminal point.
Full host, localization/layout and static results are recorded on the draft PR
against its exact final head. Android builds and publication are outside this
migration's scope; no per-PR APK is required. Stable's current dependency chain
is separate: this Preview structural migration needs an explicit companion
port after its Preview source is reviewed, rather than an automatic channel
promotion.
