# Preview and Dev releases

## Current canonical-source releases

Current source, channel builds and the complete operator flow live in the
[canonical Preview/Dev publication procedure](https://github.com/Dash1971/maia-chess-android/blob/preview/docs/PREVIEW_RELEASING.md).
Develop and freeze source on its `preview` branch; use this repository only for
Preview release tags/artifacts. Dev uses its own feed. Retain the established
operator-led publication process, existing signing host and every channel check.
The proposed automatic publisher is deferred; no new workflow permission,
credential or sealed-report system is introduced. Check the live published
version floor, exact tag/source and uploaded signed APK before publication.
Existing release tags and this repository's historical source remain intact.

## Historical procedure for older tagged source

The steps below retain the requirements and commands for this repository's
older source tags. For new canonical source, follow the linked current runbook;
do not build a second app-development tree here or call the canonical builder
without explicit Preview inputs. All channel qualification gates remain.

Use the [channel identities](BUILD_CHANNELS.md) and the version/pins in the
checked-out commit. Stable follows its own
[release procedure](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md).
A build-only request remains build-only; do not publish another channel.

## Preview

1. Check the workspace budget below. Reuse shared SDKs/caches and keep one task-owned scratch directory with compact evidence outside the repository.
2. Check upstream security advisories and dependency updates before every Preview release without waiting for a reminder; a passing lockfile check is not that review. Compare sound_effect, file_picker, share_plus, url_launcher and wakelock_plus with Lichess's current pubspec/lockfile, follow its upgrades and check their security advisories. Investigate findings and make upgrade/deferral decisions. Prepare the version and GitHub release notes, then freeze the complete source SHA. Keep release/audit/status history out of the repository.
3. Require app CI and dispatch the manual Android job on that exact source with build_android=true and expected_source_sha set to the full SHA. The canonical unsigned APK builds on Linux.
   For federated Flutter plugin upgrades, align the complete platform family
   with the inspected upstream lockfile and compile Android before freezing the
   candidate; Linux Dart analysis alone does not compile every platform branch.
4. Independently build the same clean source on another Linux host with the pinned toolchain and tool/build_android_release.sh. Require identical unsigned APK SHA-256 hashes.
5. Sign the verified Linux APK with the existing Preview key, without rebuilding. Verify identity/version, model, ABI/alignment, payloads, signature continuity and signature reconstruction from the independent unsigned APK. Use tool/verify_release_apk.py; preserve bundled license texts and notices.
6. The release operator checks the exact signed candidate on an ARM64 emulator/phone with the real 79M model: gameplay, Maia/Stockfish analysis, storage/sharing, restart recovery, changed features and a signed upgrade from the preceding Preview preserving games/settings. Bluetooth/LED/button/motor behavior needs physical hardware checks. The owner checks the published Preview on their phone; owner or Claude sign-off is not a prepublication gate.
7. Publish the signed APK, notes, SHA256SUMS.txt and compact artifact verification information as a GitHub prerelease in this Preview repository.
8. Download the public APK and verify hash, established signer and payloads against the qualified artifact. Follow [download verification](VERIFY_DOWNLOAD.md).
9. Immediately stop task-owned processes and clean generated output on every build/signing/test host. Retain compact source/model/APK hashes and results outside the repository; cleanup does not wait for another PR.

GitHub app checks run localization generation, analysis and Flutter tests. They
neither install the Android app nor qualify a signed upgrade. Preview does not
publish Stable, F-Droid or Zapstore. See [reproducible builds](../REPRODUCIBLE_BUILDS.md).

## Dev

A Dev release request includes the separate
[Dev release feed](https://github.com/Dash1971/maia-chess-android-preview-dev) by
default. This repository remains the source.

1. Check free space and run relevant automated checks. Record the source and results; do not impose Preview's full qualification solely for Dev.
2. Build once with tool/build_android_snapshot.sh: ARM64, release mode, 5M model and the existing development signer/package. Use a new version/code for a new snapshot.
3. Install on a suitable phone/emulator and smoke-test the changed behavior. Check data upgrades where affected.
4. Publish as a Dev prerelease with brief notes, canonical source SHA and known limitations. Confirm upload success.
5. Stop task-owned processes and clean bulk output after retaining compact results and hashes.

Dev needs no second matching build, full 79M qualification, production signing,
F-Droid/Zapstore checks, screenshot maintenance or post-publication re-download.
Preserve its development identity and Dev-only detailed diagnostics.

## Workspace and cleanup

Reuse shared SDK/JDK/Flutter/Gradle/pub installations. Canonical builds and
independent reproduction remain Linux. Before builds, large downloads or emulator
creation, check free disk space on the target volume against the expected work
and an adequate reserve. Monitor disk use and stop before consuming that reserve;
follow the wrapper preflight and never bypass its guards.

Create a new scratch directory outside the checkout and record its owner, host,
checkout, expected growth and emulator/container names. Keep keys/shared tools
outside scratch, full models/APKs/archives/intermediates inside it, and compact
verification information outside the repository and scratch. Example:

```sh
python3 tool/build_workspace.py init --scratch /absolute/task-results/bulk
python3 tool/build_workspace.py preflight
```

After public-download verification (Preview) or successful upload (Dev), stop
only task-owned processes and inspect the checked cleanup plan before applying:

```sh
python3 tool/build_workspace.py clean --scratch /absolute/task-results/bulk
python3 tool/build_workspace.py clean --scratch /absolute/task-results/bulk \
  --apply --builds-stopped --publication-verified \
  --evidence /absolute/task-results/verification.json \
  --report /absolute/task-results/cleanup.json
```

Use --abandoned instead of --publication-verified for failed/canceled or finished
unpublished test output, retaining diagnostics first. Omit --scratch to clean
only this checkout's generated directories. Use canonical absolute paths.
The tool protects tracked files, signing material and nested checkouts; inspect
refusals rather than widening deletion scope. Remove owned remote containers and
emulator registrations separately after stopping them.

Preserve source/history/tags, keys, shared caches, active models and other tasks'
work. Remove task-owned model/APK copies; do not archive full model binaries per
release. Retain pinned LFS references and checksums. Record removed paths, disk
space before/after, and any active output's owner, retention reason and expiry.
Remove task-owned build output, copied APKs and test emulators after verification,
and record cleanup and retained output in the release PR. Safely retire completed
checkouts only after their source is preserved.

## Branch cleanup

After a verified release, delete merged PR branches and temporary release branches
once a release tag preserves their source and they have no unique unmerged work.
Keep automatic deletion of merged branches enabled; preserve release tags.

## Android dependency cache

Checks calls the reusable `Android dependency cache` workflow before release
Maven auditing or APK building. One warmer resolves the complete release
artifacts, then saves the cache only on success. Consumers restore it read-only
and wait for warming to finish. PR caches are scoped by GitHub to that PR's
merge ref; main has its own reusable cache, which future branches can read.
A green read-only PR warmup previously discarded its downloads; this writer
and explicit job ordering prevent that repeated cold-download race.

The fingerprint covers Android build scripts, Gradle properties/wrapper, the Pub
lockfile, Flutter pin and shared warming script. Cache eviction or a new
fingerprint still requires a cold download; the existing bounded HTTP429 retries
retain diagnostics and fail when exhausted. A cache is an optimization, never a
release/security gate or proof of reproducibility. If warming fails, inspect its
logs and rerun it on `main` after upstream recovers. Canonical APK builds remain
manual and pinned to the exact reviewed source; independent reproduction and
all channel-specific publication checks still apply. No Maven mirror or version
refresh is introduced.

See [GitHub cache scope](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching#restrictions-for-accessing-a-cache).
