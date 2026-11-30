# Preview 2.7.0-beta.2

Published 30 November 2026: [release](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.2). Reviewed #290 and release #291 are merged. Stable 2.6.0 and Dev 2.6.0-alpha.2-dev publications are unchanged.

## Changes

Drills now use the existing game screen, sharing normal board interaction, single/stacked premoves, history, player rows, clocks, menus, lifecycle, wake lock and Analysis preferences. Drill preparation, goals/results, first-move clock activation, Maia’s 30-second bonus, separate recovery and explicit saving remain specific to practice.

Human move timing in regular games, drills and custom controls now selects the existing distributions using initial seconds + 40 × increment. Drills use Maia’s initial allowance. Save retry completes both checkpoint and archive writes, unsaved setup/Analysis exits respect Cancel, and terminal premoves cannot continue a finished game. Beta.1 checkpoints remain readable; newer unsupported formats remain protected.

## Qualified source and artifact

- Frozen source/tag: `8527f0bb0250fb93dbec89e74c81f9eb6fbb222b` / `v2.7.0-beta.2`.
- Release merge: `a642fa20de883438030a7d99e5e01665cbf39b53`; its full Git tree equals the qualified source.
- Version 2.7.0-beta.2+2702, package `com.dash1971.maia_chess.preview`, 79M model.
- APK 459,931,203 bytes. Signed SHA-256 `96c90914a7dc31e31b94f42c28788a767600fe80f7eccb1d0cbe1cb11a9e93ec`.
- Canonical and independent Linux unsigned SHA-256 `0a2b6eb01703f27eb616c6fc9bc1da950d5c99ff8bd7ebfc7cb71d4647de57b2`.
- Established signer SHA-256 `cd6c07c4efacf52bcccb83009b522c1dcad4a171197505a486f0a58edb6f172e`.
- Actual public APK, verification ZIP and checksum list downloaded directly from GitHub on the signing Mac; hashes, certificate, complete payload comparison, approved artwork/notices, model pins, ABI set and 16KiB alignment passed. [Public receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.2/public-download-verification.json) and `verification.zip` are release assets.

## Qualification

[Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46358793358) passed both required jobs: 2,343 host tests, 40 explicit Preview checks, 12 Stable policy checks, analysis/localization/native-policy and verification-tool checks. All 248 focused Preview review tests passed.

The full ARM64/real 79M suite passed 18 Android tests, with 27 promotion regressions, 3,000 independent chess positions and 512 variation trees. Production signing, complete payload checks and signature reconstruction from the independently built unsigned APK were byte-identical.

Actual production-signed beta.1→beta.2 upgrade retained app UID, saved files, game/settings and sampling records. A played beta.1 version-1 drill migrated to version 2 with the same attempt/moves and no repeated clock bonus. Installed production checks passed frozen 30/60-second clocks, a legal human move and real Maia reply, restart/Resume, explicit Save adding exactly one archive while preserving others, independent PGN parsing/per-side clock tags, Retry/flip and portrait/landscape/tablet shared-screen controls. The completed, unfinished and checkmate archive/restart upgrade fixtures all passed. Viewports were emulated; this is not physical device performance or new hardware acceptance.

## Upstreams and repairs

[Fresh 30 November upstream review](../dependency-audit-2026-11-30-preview27-beta2.md) records 63 clear exact-version OSV queries and 19 reviewed Pub update deferrals. ONNX GitHub release/advisory feeds were unavailable; servicing/Maven and exact-version review are explicit limits. Scanner F-Droid acceptance remains unresolved before Stable promotion; the owner’s Preview publication authorization persists. Grand Kingdom acceptance remains passed.

Operator failures retain separate failed diagnostics. Overlapping local Flutter commands invalidated generated assets: all 20 tests in affected files passed serially and isolated full CI passed. A baseline driver was resumed after explicitly launching the app. A stalled signed SFTP transfer resumed after matching prefix hashes and then matched the final signed hash. An ADB shell-token quoting error was corrected before all 3 archive fixtures passed. The signing Mac’s Python 3.10 public-download driver switched to the checked portable digest helper and repeated all downloads/assertions. App source/bytes and required assertions stayed unchanged through these repairs.

## Cleanup and documentation

Cleanup followed the actual public-download check, before documentation CI. The owned emulator/AVD, Linux container, intermediates, APK/archive/model copies and virtual environment were stopped/removed on every participating host. Task-owned source checkouts were retired after tag/tree verification; shared SDK/JDK/Flutter/Gradle/pub/LFS caches, keys and other active checkouts were preserved.

- mac: 70.2→79.3 GiB free; owned scratch and source checkout retired.
- linux: 78.7→83.5 GiB free; owned scratch and source checkout retired.
- signing: 126.5→127.9 GiB free; owned scratch and source checkout retired.

The CI unsigned APK artifact is deleted after public verification; compact CI provenance retains its normal expiry. Compact evidence is retained in the verified Mac mini archive under the workspace policy, with only an archive pointer locally. No full model archive is retained.

README/roadmap, channel status, drill guide and Stable 2.7 carry-forward notes were reconciled. The shared operator guide now requires serial Flutter commands per checkout and explains quoted ADB adapters. Its identical [Stable companion #98](https://github.com/Dash1971/maia-chess-android/pull/98) remains draft/unmerged; 24 UI-helper and 12 workspace tests pass per repository. No Stable app promotion/publication is authorized here.
