# Preview 2.7.0-beta.3

Published: **[2.7.0-beta.3+2703](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.3)**. Prepared November 30, 2026; GitHub publication recorded at `2026-11-30T15:07:53Z`.

Endgame drill menus are easier to use, with two new practice collections.

- Add **Queen + king with pieces** and **Two queens with pieces**: your bishop, knight and two pawns start alongside the mating material; Maia has a lone king.
- Opening Endgame drills always shows setup. Unfinished attempts offer **Resume drill**; finished attempts add **Return to menu**. Choose **Save game** before leaving if you want to retain a finished attempt.
- Larger drill and Home menus, **Goal & technique** beneath Start, and practice tips.
- Faster first-use defaults: 10 seconds for queen-through-rook mating drills, 30 seconds for pawn drills, and one minute for bishops, bishop-and-knight, Lucena and Philidor. Saved time choices remain unchanged.

The drills keep the regular game screen, premoves, clocks, analysis and separate recovery. Offline scanning, Open Brilly Finder and earlier features carry forward. Stable and Dev releases are unchanged.

Install the gold-icon Preview alongside Stable. Download the APK below, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate app data; export PGNs to move games between channels.

Qualification and exact source, signing, reproducibility, ARM64/79M native and beta.2 upgrade evidence are retained in `verification.zip` and the release report. Verify the APK with `SHA256SUMS.txt`.

## Qualification

All required checks passed for frozen source `9d35bf9f610c1e1116e363921946feaa40d288c0`. PR #294 received a source review, clean static analysis and 171 focused regressions. Stable has no drills to patch; they await the separately authorized 2.7 promotion. No shared tooling change requires a companion PR.

The upstream review is in [the dated review](preview-2.7.0-beta.3-upstream.md).

## PGN regression fixture repair

Initial manual CI failed the existing PGN copy yield-order assertion twice, while separate exact-source PR CI passed. The fixture mixed a zero-delay fake timer with a real isolate. It now explicitly advances `Duration.zero` before waiting for the worker; all responsiveness/content/source-preservation assertions and existing limits remain. No production code changed.

All 15 focused PGN regressions pass in Stable and Preview. Twenty repeated Preview surface checks pass. A synchronous-stripping mutation fails both intended responsiveness assertions, and production `Isolate.run` was restored before freezing this source. The identical test-clock correction is linked in [Stable companion #99](https://github.com/Dash1971/maia-chess-android/pull/99); its merge state will be recorded separately. Stable app version and publications remain unchanged. Full release qualification is rerun for the corrected source.

## Final qualification and publication

- Canonical [CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46441970417) passed test and Android jobs on the exact frozen source.
- Independent Linux unsigned SHA-256: `ad6f6efd5acaf6435a2cc85c8c7c8da37c3dd5bc0eb48a98f0157516281251f6`, byte-identical to canonical CI.
- Production-signed APK SHA-256: `683983bcd8daa233bcda39688affa5bce981181dde366b99bbd95afce677e080`; 460127811 bytes. Established certificate: `cd6c07c4efacf52bcccb83009b522c1dcad4a171197505a486f0a58edb6f172e`. Package `com.dash1971.maia_chess.preview`, version 2.7.0-beta.3 / code 2703, 79M model, three ABIs, 16 KiB alignment, artwork/licence notices and byte-identical signature reconstruction passed.
- All 18 ARM64/real79M native tests,27 promotion regressions, 3,000 independent chess positions and 512 variation trees passed again on the corrected source.
- Actual production-signed beta.2 upgrade preserved UID, ordinary active/archive games, explicit settings and a played drill. Both new families retained their own bishop/knight/two pawns against a lone king; initial 10/40 clocks, real Maia play, restart/Resume, explicit saving, completed-menu/Home navigation, tips and portrait/landscape/tablet checks passed. All 3 completed/unfinished/checkmate archive/restart fixtures passed.
- Public APK,verification.zip and checksum downloads matched GitHub digests and the qualified bytes. Signer,payload,model and alignment were rechecked on the actual public download.

The two initial manual CI failures and rejected all-real-tap fixture experiment remain in compact diagnostics. The accepted fixture correction retains every responsiveness/content assertion and existing limit; its synchronous-worker mutation fails both intended assertions. Stable companion #99 has its separate CI/merge receipt. No app production code changed for that repair.

## Cleanup and documentation

Immediately after public-download verification, the owned emulator and processes were stopped; checked cleanup removed bulk/intermediates,downloaded/signed/reconstructed APK copies,virtual environment and emulator data on the primary Mac,Linux build host and signing Mac. The Linux container and completed source checkouts were retired. Shared tools,caches,signing keys and other work were preserved. Before/after disk space and removed paths are in the cleanup receipts. Compact evidence is retained in the verified Mac mini archive at `/srv/macbook-archives/release-evidence`; no full models or release packages are archived locally.

README,roadmap,channel table,drill guide/specification and release index were reconciled after publication. Old prototype banners now link the accepted scanner licensing decision; training disclosures remain intact. Stable and Dev releases remain v2.6.0 and v2.6.0-alpha.2-dev. Stable #97 remains draft for 2.7; issue #285 remains open after its owner reopened it.

This emulator qualification does not establish physical phone/tablet performance or new board hardware acceptance. Existing Grand Kingdom acceptance remains passed. Scoped Preview upstream/OSV review is not a full Stable transitive-Maven audit; scanner licensing acceptance does not claim formal F-Droid approval.
