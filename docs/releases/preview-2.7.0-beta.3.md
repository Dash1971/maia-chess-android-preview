# Preview 2.7.0-beta.3

Release candidate: **2.7.0-beta.3+2703**, November 30, 2026. Publication pending.

Endgame drill menus are easier to use, with two new practice collections.

- Add **Queen + king with pieces** and **Two queens with pieces**: your bishop, knight and two pawns start alongside the mating material; Maia has a lone king.
- Opening Endgame drills always shows setup. Unfinished attempts offer **Resume drill**; finished attempts add **Return to menu**. Choose **Save game** before leaving if you want to retain a finished attempt.
- Larger drill and Home menus, **Goal & technique** beneath Start, and practice tips.
- Faster first-use defaults: 10 seconds for queen-through-rook mating drills, 30 seconds for pawn drills, and one minute for bishops, bishop-and-knight, Lucena and Philidor. Saved time choices remain unchanged.

The drills keep the regular game screen, premoves, clocks, analysis and separate recovery. Offline scanning, Open Brilly Finder and earlier features carry forward. Stable and Dev releases are unchanged.

Install the gold-icon Preview alongside Stable. Download the APK below, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate app data; export PGNs to move games between channels.

Qualification and exact source, signing, reproducibility, ARM64/79M native and beta.2 upgrade evidence are retained in `verification.zip` and the release report. Verify the APK with `SHA256SUMS.txt`.

## Qualification

Exact source and completed results will be recorded after qualification and publication. PR #294 received a source review, clean static analysis and 171 focused regressions. Stable has no drills to patch; they await the separately authorized 2.7 promotion. No shared tooling change requires a companion PR.

The upstream review is in [the dated review](preview-2.7.0-beta.3-upstream.md).

## PGN regression fixture repair

Initial manual CI failed the existing PGN copy yield-order assertion twice, while separate exact-source PR CI passed. The fixture mixed a zero-delay fake timer with a real isolate. It now explicitly advances `Duration.zero` before waiting for the worker; all responsiveness/content/source-preservation assertions and existing limits remain. No production code changed.

All 15 focused PGN regressions pass in Stable and Preview. Twenty repeated Preview surface checks pass. A synchronous-stripping mutation fails both intended responsiveness assertions, and production `Isolate.run` was restored before freezing this source. The identical test-clock correction is linked in [Stable companion #99](https://github.com/Dash1971/maia-chess-android/pull/99); its merge state will be recorded separately. Stable app version and publications remain unchanged. Full release qualification is rerun for the corrected source.
