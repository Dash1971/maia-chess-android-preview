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

## Guides

- [Play and clocks](docs/PLAY_AND_CLOCKS.md): start a game, use premoves and game controls, and resume saved clock readings.
- [Analysis and Review](docs/ANALYSIS_AND_REVIEW.md): compare Maia/Stockfish, explore variations and run computer analysis.
- [PGN and Recent games](docs/PGN_AND_RECENT_GAMES.md): import, browse, recover and export games with supported annotations.
- [Board scanner](docs/BOARD_SCANNER.md): read a diagram photo into the editor and check the result.
- [Electronic boards](docs/ELECTRONIC_BOARDS.md): connect Chessnut or Grand Kingdom and use their supported workflows.
- [Drills](docs/DRILLS.md): choose an endgame goal, practice, resume and explicitly save an attempt.
- [Maia settings](docs/MAIA_SETTINGS.md): understand ratings, sampling, move history, timing and local capture.

The [architecture](docs/ARCHITECTURE.md) explains implementation ownership.
[Privacy](PRIVACY.md) and [third-party notices](THIRD_PARTY_NOTICES.md) cover local
data, permissions and licensing.

## Preview roadmap

The current Preview development focus is 2.8:

- [Book move labels and review counts](https://github.com/Dash1971/maia-chess-android-preview/issues/366).
- [An expanded computer-analysis overview](https://github.com/Dash1971/maia-chess-android-preview/issues/435).
- Smaller [CI/tooling](https://github.com/Dash1971/maia-chess-android-preview/issues/428), [documentation](https://github.com/Dash1971/maia-chess-android-preview/issues/433) and [obsolete-board code](https://github.com/Dash1971/maia-chess-android-preview/issues/439).

These are Preview work, not a promise about an installed Stable build. See the
[latest release notes](https://github.com/Dash1971/maia-chess-android-preview/releases)
for published behavior.

## Electronic board support

Chessnut Air/Go and Pro, and Grand Kingdom are supported within the limits in
[Electronic boards](docs/ELECTRONIC_BOARDS.md). Bluetooth hardware is optional
for ordinary phone play.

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
