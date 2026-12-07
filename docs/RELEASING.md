# Preview and Dev releases

Use the [channel identities](BUILD_CHANNELS.md) and the version/pins in the
checked-out commit. Stable follows its own
[release procedure](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md).
A build-only request remains build-only; do not publish another channel.

## Preview

1. Check the workspace budget below. Reuse shared SDKs/caches and keep one task-owned scratch directory with compact evidence outside the repository.
2. Prepare the version and release notes, then freeze the complete source SHA. Notes go in GitHub Releases, not checked-in audit, status or qualification pages. Check upstream manually when updating dependencies; investigate security concerns relevant to the release without adding a written dependency-deferral gate.
3. Require app CI and dispatch the manual Android job on that exact source with build_android=true and expected_source_sha set to the full SHA. The canonical unsigned APK builds on Linux.
4. Independently build the same clean source on another Linux host with the pinned toolchain and tool/build_android_release.sh. Require identical unsigned APK SHA-256 hashes. Mac builds and ARM64 emulator checks are supported, but a Mac APK does not substitute for the canonical Linux artifact.
5. Sign the verified Linux APK with the existing Preview key, without rebuilding. Verify identity/version, model, ABI/alignment, payloads, signature continuity and signature reconstruction from the independent unsigned APK. Use tool/verify_release_apk.py; preserve bundled license texts and notices.
6. Owner and Claude manually check the exact candidate on an ARM64 emulator/phone with the real 79M model: gameplay, Maia/Stockfish analysis, storage/sharing, restart recovery, changed features and a signed upgrade from the preceding Preview preserving games/settings. Bluetooth/LED/button/motor behavior needs physical hardware checks.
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

Keep shared SDK/JDK/Flutter/Gradle/pub installations. Canonical builds and
independent reproduction remain Linux; Mac/ARM64 testing is supported. Before
builds, large downloads or emulator creation, check the target volume and budget
expected growth plus at least 10 GiB free reserve. Mac builds need at least
25 GiB free at start. Monitor disk use and stop before consuming the reserve;
never bypass wrapper guards.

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
python3 tool/build_workspace.py clean --scratch /absolute/task-results/bulk   --apply --builds-stopped --publication-verified   --evidence /absolute/task-results/verification.json   --report /absolute/task-results/cleanup.json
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
Safely retire completed checkouts only after their source is preserved. Keep
automatic deletion of merged branches enabled; never delete unique unmerged work.
