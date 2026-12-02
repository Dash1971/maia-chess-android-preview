# Saved-game recovery — adopted Recent policy

On December 3, 2026, the owner chose the smaller Recent-based option and accepted
less recovery protection. PR #337 now retains a selected logical ordinary game
(including raw JSON-only tails, ID/date and clocks) through the existing Recent
archive, then releases a known failed conversion checkpoint. Read-only PGN
export validates the recorded PGN; it cannot export unavailable JSON-only moves.
Failed Review edits, standalone Analysis and drill progress may be dropped.
Future formats, unsupported castling setups and malformed source PGN are rejected
without entering this recovery path. Successful D50 conversion remains unchanged.
There is no opaque file/generation preservation, ZIP export or Settings action.
Actual replacement counts and checks are reported in PR #337; canonical contract
consolidation is in progress separately. The following rejected proposal is
retained only as historical cost/evidence, not current behavior or pending policy.

## Historical rejected full-file proposal

Draft recovery proposal included in PR #337 for review, not a published release
or recorded owner approval of the additional recovery UI/cost. The owner-approved
D50 choice remains one-time conversion with original preservation on failure.
The failed-active-record flow and explicit access to its preserved originals
are the concrete follow-up proposal discussed in [#77](https://github.com/Dash1971/maia-chess-android-preview/issues/77#issuecomment-7355681292).
The earlier export-only branch was publicly pushed; it was not a release.

Known conversion failures preserve verified opaque primary/previous/pending
bytes and original identity/checksums before writing an active Home tombstone.
Old preference JSON is preserved verbatim. Future-format preflights are separate
and never quarantine or overwrite anything. Archive selection failures stay
listed and untouched. Copy failures leave the original active slot available
for retry. Diagnostics are best-effort and contain sanitized metadata only;
verified copies, the durable tombstone and the UI exception govern recovery.

The recovery warning permits normal initialization and queued Open-with PGN
delivery to finish. It explains that originals are preserved and links to
**Export recovery files**, also available in Settings. The existing Android
PgnDocuments picker/result/IO executor streams a ZIP from the fixed private
`sessions/recovery` and `endgame-drills/recovery` directories. No caller supplies
a source path. ZIP entries include their fixed root so equal batch names remain
separate. Settings checks both roots. Drill setup uses the same existing
translated preserved-recovery warning, only for known recovered failures;
successful/null restoration and unrelated failures clear that reason. The 34-line
pure Kotlin helper reads opaque bytes, without a new save decoder or screen.
Canceling or successfully exporting never deletes originals. There is no
automatic sharing.

Only an atomically completed manifest makes a verified batch exportable.
Unfinished `.copy-*`/manifest files stay retained and are excluded from readiness
and ZIP export. Export includes only the known original-generation filenames
and completed manifests; no partial batch is presented as a complete recovery.
The two app-specific messages have all ten translations and official Flutter
generated output. This is editorial translation, not native-speaker certification.

Additional runtime source against the previous #337 head `f21eef4`:

| Recovery component | Maintained lines added |
| --- | ---: |
| Opaque preservation/load/preference-recovery block | 91 |
| Sanitized exception and old-preference bridge | 9 |
| Export access/readiness and Android ZIP path | 83 |
| Recovered-state warning/initialization | 32 |
| **New maintained runtime** | **215** |
| **Generated localization** | **82** |
| **Total additional recovery runtime** | **297** |

The 215 maintained lines comprise 174 Dart and 41 Kotlin lines. This is separate
from the existing one-time converter (157 lines at `f21eef4`, plus its original
eight-line exception). The converter now occupies 173 lines after 16 exact legacy-note cleanup lines.
Current-feature ordinal paths/promotion/admission are counted separately; none are hidden as copied or
generated code. The initial export-only 70-line estimate was not the all-in cost.

Exclusive current maintained blocks are **reader 173 + exception 11 + other
recovery 212 = 396 lines**, with 82 generated localization lines separately.
The 215 incremental recovery total includes the exception's three-line growth;
its remaining 212 lines are the writer/preference bridge/export/UI. Existing
generic repository/schema infrastructure remains in the overall source totals.
No automatic expiry, original deletion or perpetual second tree is introduced.

Focused real-file/widget tests cover preserved bytes/identity, idempotent
recovery, interrupted copying, all-generation future-format guards, failed
archive selection, fresh start/save/reopen, warning behavior, queued PGN delivery
and explicit/canceled export. The warning alone is capped at 25% of usable
viewport height and scrolls independently, retaining its live-region semantics.
All ten locales at 200% text scale pass portrait 320×640 and landscape 640×320
checks for overflow, enabled/reachable Start and Analysis, and canceled export. The drill setup also passes all eight English/German/French/Russian short
portrait/landscape cases at 200% with matching viewport metrics, no overflow,
and reachable enabled Retry, Start and Home actions; its existing setup scroll
layout is unchanged. Native ZIP tests cover invalid UTF-8 bytes,
repeat export, partial batches, unchanged originals and outside-link rejection.
Prior export-only `e64e73a` completed existing full CI 46948118269 successfully;
that result does not qualify the later writer/manifest/UI source. Exact final
checks are reported with their commit, without an APK claim.

This is a Preview 2.7 app recovery proposal. Stable 2.6 lacks the native tree and
D50 converter, so there is no standalone Stable tooling port. Carry the same
export/test helper with a coherent 2.7 app promotion and qualify channels
separately; this draft authorizes no merge, promotion or release.

## Smaller Recent alternative — pending owner choice

A decoded ordinary game could instead use the existing Recent archive and PGN
export. This would retain its logical JSON data and ID/date, but normal archival
re-encodes one selected generation, freezes its active clock state, and does not
retain byte-identical primary/previous/pending files. Review archival extracts
only its active game; standalone Analysis and drill checkpoints are excluded.
This is not an equivalent replacement for opaque original preservation.

Read-only probes confirm that a known JSON-tail conversion failure currently
blocks export of an otherwise valid recorded PGN. A narrow fallback could read
that original PGN while preserving all future-format rejections and the existing
exporter's legal-move/resource validation. It would export only PGN content;
JSON-only editable tails/notes would remain unavailable to that export and the
record would still fail to reopen. Successful one-time conversion must remain
the normal path. All six active/archive generation future guards rejected
without writes in the bounded probe.

Estimated alternative recovery work for decoded ordinary games only is 50–90
maintained Dart lines beyond the 173-line reader and 11-line exception, with
roughly 40–45 generated lines for one honest warning and no new Kotlin. These
are estimates, not implemented counts or owner approval to discard raw
generations, Review edits, Analysis or drills. The current two-root correction
adds exactly 17 maintained runtime lines (15 Dart, two Kotlin), zero generated
lines and zero strings to the preceding recovery proposal. No legacy decoder,
shared normal/drill slot, arbitrary export path or automatic sharing is added.
