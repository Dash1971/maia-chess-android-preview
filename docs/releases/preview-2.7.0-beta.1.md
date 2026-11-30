# Preview 2.7.0-beta.1 — 30 November 2026

> Later licensing decision: [accepted for Stable 2.7](../decisions/2026-11-30-board-scanner-stable.md). This supersedes the pending scanner licensing condition recorded below.

[Published prerelease](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.1) · [integration #288](https://github.com/Dash1971/maia-chess-android-preview/pull/288) · reviewed PRs [#283](https://github.com/Dash1971/maia-chess-android-preview/pull/283), [#284](https://github.com/Dash1971/maia-chess-android-preview/pull/284), [#286](https://github.com/Dash1971/maia-chess-android-preview/pull/286), [#287](https://github.com/Dash1971/maia-chess-android-preview/pull/287). All are merged.

## Delivered

- Offline Open Board Scanner through Home → ⋮ → Scan board and Board Editor's camera. Review/correct the result, rotate the position when necessary, then explicitly open Analysis or continue play.
- Fourteen endgame drills, automatic color, first-move clock activation, Maia's 30-second timed allowance and explicit saving to Recent games.
- Open Brilly Finder for Brilliant awards using existing offline Stockfish analysis, with saved PGN quality symbols and Include analysis exports.
- Official Stockfish output-buffer race fix and deterministic board-reset verification.

The maintainer explicitly authorized Preview publication and directed that F-Droid acceptance of the scanner's disclosed training-data/licensing basis be addressed before Stable promotion. Code/weights remain AGPL-3.0-only with their full provenance notice. This release does not publish Stable, Dev, F-Droid or Zapstore.

## Exact artifact and qualification

- Frozen source/tag: `e103f69c9fe4e46015ad657685543db6e22e1553` / `v2.7.0-beta.1`; code **2701**, package `com.dash1971.maia_chess.preview`, 79M model.
- Integration merge `c17137ed91f32f88433d77668f473090c16feb44` has exactly the qualified source tree. The original heads were preserved through merge ancestry.
- [Canonical exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46276583500) passed test and Android jobs. Independent Linux reproduction matched unsigned SHA-256 `6399cce1fc98a3721cd4cd51a89dd5984cc22fde8aa1a9d79773084a80e6520b`.
- Signed/public APK: **460,029,507 bytes**, SHA-256 `5357965bef1c6cf6bd6509269c94bf04f865f7e7af53f3ec2c628c2a26fddb68`. Established signer `cd6c07c4efacf52bcccb83009b522c1dcad4a171197505a486f0a58edb6f172e`; signature reconstruction from the independent unsigned APK was byte-identical.
- Identity, three ABIs, ZIP/ELF 16 KiB alignment, 79M model, scanner/classifier hashes, artwork/notices and retired scanner/Pegasus exclusions passed. The permission set is unchanged from beta.13, with no added camera/media/storage/Internet permission.
- Full ARM64 real79M Preview native suite: 16 cases, plus 2 additional native cases, 3000-position/512-variation oracles and 27 promotion regressions passed.
- Actual production-signed beta.13→2.7 beta.1 upgrade preserved UID, saved games/settings and sampling captures; real79M play and three synthetic active/archive/restart fixtures passed.
- Installed scanner checks matched three pinned generated images plus an EXIF6 JPEG derivative. Manual erase/correction, position rotation/view flip, exact-FEN Analysis handoff, cancellation, rejection/retry and temporary-file cleanup passed. A fresh Home entry preserved all 3 archived PGNs and the separate drill checkpoint.
- An 82-ply actual Stockfish/Brilly run saved 3 Brilliant awards. Visible summary, cancellation, Save/Share/Copy with and without analysis, separate-UID URI/clipboard reads, saved-game graph reopening and process restart passed without an automatic full reanalysis.
- Drill checks verified frozen visible 30/60 clocks, legal Black move `b3b4` and actual Maia reply `h2g3`, charged clocks, recovery without another bonus and explicit saving of exactly 1 archive without changing existing archives. Independent PGN parsing confirmed both moves and per-side 60/30 headers.
- Host validation included 440 updated-engine/classifier cases,55 scanner JVM checks,57 Stable engine/reset cases,144 Preview/185 Stable Python checks, clean analysis and catalog/terminology contracts. Completed editorial translation review was not repeated. [Dated upstream review](../dependency-audit-2026-11-30-preview27-beta1.md) records 63 clear exact-lock OSV queries, four targeted upgrades and 19 explicit deferrals.

The release provides [SHA256SUMS.txt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.1/SHA256SUMS.txt), the compact [qualification bundle](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.1/verification.zip), and the subsequent [actual public-download receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.1/public-download-verification.json). The actual public APK was downloaded and verified against the qualified artifact before final artifact cleanup.

## Evidence limits

Generated images establish integration, not independent recognition accuracy. External-camera cancellation/unavailability was checked; physical-camera recognition and actual camera process-death recovery remain follow-up coverage. Post-check emulator PSS is not peak-memory or lower-end-device measurement. Oversize rejection, unchanged position, empty temporary storage and immediate retry were verified; its transient notice was not retained. These limits and the unavailable ONNX GitHub advisory/release feeds are preserved in the bundle. Broader scanner quality/F-Droid work remains in [#179](https://github.com/Dash1971/maia-chess-android-preview/issues/179).

## Cleanup and shared process

Completed private qualification workspaces were retired first, with one signed candidate retained for the maintainer's publication decision. After the actual public-download check, the retained candidate and all downloaded APK/archive copies were removed using checked cleanup before documentation CI. The owned emulator, AVD data, Linux container, native output, virtual environment and materialized model copies were removed; shared SDKs/caches/keys and other active work were preserved. Compact evidence is retained for verified Mac mini archival; no APK/model binaries enter that archive.

Private cleanup free space: primary Mac 73.0→82.2GiB, independent Linux SSD 78.8→83.7GiB, signing Mac 127.0→127.9GiB. Publication-download scratch and the final 439MiB candidate were additionally removed after verification. Temporary source-only documentation checkouts are retired after their commits are pushed, before CI waits.

The shared Linux Pub cache was relocated with full checksum/metadata verification to persistent SSD storage, retaining ownership/access and its legacy compatibility link. Both channels use the same path; it is a shared cache, not disposable release output. No repository disk guard was weakened.

Existing common UI and NNUE helpers are byte-identical across both repositories. [Stable #97](https://github.com/Dash1971/maia-chess-android/pull/97) carries the applicable engine/NNUE tooling fix and remains draft/unmerged on #96, with CI passed. [Stable #98](https://github.com/Dash1971/maia-chess-android/pull/98) mirrors the operator guidance on #97 and also remains draft/unmerged. Stable 2.6.0 and Dev 2.6.0-alpha.2-dev publications are unchanged. Feature guides remain Preview-owned until a separately approved Stable promotion.
