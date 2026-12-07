# Mobile Maia Preview

Mobile Maia is an offline Android chess app for playing against
[Maia-3](https://github.com/CSSLab/maia3) and reviewing games with Maia and
Stockfish. Models and engines run on the device; release builds have no Internet
permission, accounts, ads or automatic uploads.

Preview is the gold-icon prerelease channel. It installs beside blue Stable and
red Dev with separate games and settings. See [channel identities](docs/BUILD_CHANNELS.md)
and [GitHub release notes](https://github.com/Dash1971/maia-chess-android-preview/releases).

## Install and update

Download the APK and SHA256SUMS.txt from the
[latest Preview release](https://github.com/Dash1971/maia-chess-android-preview/releases).
Allow Android to install from your download app, then
[verify the download](docs/VERIFY_DOWNLOAD.md). Updates signed with the same key
preserve this channel's data. Export important games as PGN before testing.

For Obtainium, add this repository URL and enable prereleases. Stable has its own
[installation and user guide](https://github.com/Dash1971/maia-chess-android/blob/main/docs/USER_GUIDE.md),
including F-Droid and Zapstore instructions.

## Use the app

- Play Maia at target-player ratings 600–2600, with optional human timing, opening variety and sampling controls. These ratings describe modeled human play, not calibrated competitive strength.
- Review saved games or open the in-memory Analysis Board. Compare Stockfish with one or two independently rated Maia analyses, edit variations, and export PGN with or without computer annotations. Saved-game Review retains content edits; standalone Analysis is lost when closed or killed.
- Import individual or multiple PGN games through Recent games or Analysis. The shared input limit is 5 MiB; duplicate imports are skipped. PGN carries chess content, not preferences or live board/clock state.
- Practice sixteen endgame drills on the normal game board. Use the explicit Save action to retain an attempt.
- Scan a selected photo or camera image through Home or Board Editor. Scanning targets 2D diagrams; check the placement, orientation, side and castling rights before continuing. Processing is local, with temporary image copies deleted afterward.
- Choose board/piece designs, appearance, clocks and ten interface languages in Settings. Sampling capture is optional, local and manually exported.

The [Stable user guide](https://github.com/Dash1971/maia-chess-android/blob/main/docs/USER_GUIDE.md)
explains the shared controls. Preview-specific changes are described in its
release notes. [Privacy](PRIVACY.md) and [third-party notices](THIRD_PARTY_NOTICES.md)
cover local data, permissions and model/artwork licensing.

## Electronic board support

Chessnut Air/Go and Pro are supported. Grand Kingdom supports standard-position,
untimed games with assisted Maia promotion; interrupted motor sessions, takebacks
and midgame restores continue on the phone. Arbitrary-position continuation is
Chessnut-only. Pegasus support is withdrawn because initialization licensing
remains unresolved. Bluetooth hardware is optional for ordinary phone play.

## Build

Use Git LFS, the Flutter version in .fvmrc, JDK 17 and Android SDK 36. Reuse your
existing SDKs and caches. The 79M model is large; read the
[disk and cleanup instructions](docs/RELEASING.md#workspace-and-cleanup) first.

```sh
git clone https://github.com/Dash1971/maia-chess-android-preview.git
cd maia-chess-android-preview
git lfs install
git lfs pull
flutter pub get --enforce-lockfile
python3 tool/verify_model.py
tool/build_android_release.sh
```

The unsigned APK is build/app/outputs/flutter-apk/app-release.apk. Official
publication requires the independent Linux reproduction and signing procedure
in [Releasing](docs/RELEASING.md); see [reproducible builds](REPRODUCIBLE_BUILDS.md)
and [model provenance](MODEL_PROVENANCE.md). For the separate ARM64/5M Dev app,
use tool/run_android_dev.sh or tool/build_android_snapshot.sh.

## Contribute and get help

[Report a Preview bug](https://github.com/Dash1971/maia-chess-android-preview/issues)
with the version, Android/device details and a minimal PGN/FEN or reproduction.
[Testing Preview](docs/TESTING_PREVIEW.md) explains channel-specific reports.
Join the [Mobile Maia forum](https://mutechess.org/forum/mobile-maia) for discussion.
See [Contributing](CONTRIBUTING.md), the [architecture](docs/ARCHITECTURE.md),
[current Maia differences](docs/LICHESS_DIFFERENCES.md), [security reporting](SECURITY.md)
and [AGPL-3.0-only license](LICENSE).
