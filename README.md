# Mobile Maia Preview

Mobile Maia is an offline Android chess app for playing against
[Maia-3](https://github.com/CSSLab/maia3) and reviewing games with Maia and
Stockfish. Models and engines run on the device; release builds have no Internet
permission, accounts, ads or automatic uploads.

Preview is the gold-icon prerelease channel. It installs beside blue Stable and
red Dev with separate games and settings. See [channel identities](docs/BUILD_CHANNELS.md)
and [GitHub release notes](https://github.com/Dash1971/maia-chess-android-preview/releases).

## Source and repository roles

[Dash1971/maia-chess-android](https://github.com/Dash1971/maia-chess-android) is now
the canonical repository for source, issues, pull requests and current
documentation for every channel. Develop on its
[`preview` branch](https://github.com/Dash1971/maia-chess-android/tree/preview);
Stable `main` receives tested Preview changes only after promotion approval.

This repository previously hosted Preview feature development, issues and PRs,
with reviewed changes promoted to Stable. It now hosts **Preview build releases**
and retains historical source, releases and discussions. Open issues have moved
to the canonical repository with redirects; historical PRs link to their draft
replacements there. Do not open new app-development PRs here.

Preview download/Obtainium URLs, package ID, gold icon, signer and separate data
stay the same. The [migration tracker](https://github.com/Dash1971/maia-chess-android/issues/139)
records the branch/build/publication setup and validation. A branch name alone
does not select Preview packaging: the canonical unflavored build still uses
Stable's identity unless explicit channel inputs are supplied. Channel builds
and the first canonical-source Preview are now qualified.

## Current Preview: 2.9.0-beta.1

[Preview 2.9.0-beta.1 / code 2901](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.9.0-beta.1) is published from canonical source
`9c609b9049142afca71f1b53f7118b5db9afe9ca`. It begins the 2.9 cycle with
clearer PGN filenames, ONNX Runtime 1.25.1 and Chessground 11.1.1. The public
APK and original signer/model are verified; release verification describes
actual checks and remaining hardware/test-harness coverage. Stable stays 2.8.0.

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

Current development guidance lives in the
[canonical repository](https://github.com/Dash1971/maia-chess-android/tree/preview/docs).
The retained local guides below describe this repository's historical source;
use a release's notes and exact source tag for that APK's behavior and checks.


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

Development planning now lives in the
[canonical issue tracker](https://github.com/Dash1971/maia-chess-android/issues).
The following 2.8 testing context is retained from the historical Preview cycle.


The 2.8 Preview cycle focuses on [saved-game Review and analysis](docs/ANALYSIS_AND_REVIEW.md),
[Recent games and filters](docs/PGN_AND_RECENT_GAMES.md), and [finished-drill saving](docs/DRILLS.md).
Test signed upgrades that preserve games/settings, paging and filtering large
Recent libraries, and returning to the same list position. Exercise mixed-validity
PGN imports, export progress and cancellation, saved drills, and settings after
restart. Check the draw-claim pause and automatic-threefold setting, loading FEN/EPD,
and the speed icons in Recent. Check resignation while Maia thinks, Review analysis and the board
editor in portrait, landscape and larger text, and [report reproducible issues](https://github.com/Dash1971/maia-chess-android/issues).
Preview work does not authorize a Stable release. See the
[latest release notes](https://github.com/Dash1971/maia-chess-android-preview/releases)
for published behavior and known limits.

## Electronic board support

Chessnut Air/Go and Pro, and Grand Kingdom are supported within the limits in
[Electronic boards](docs/ELECTRONIC_BOARDS.md). Bluetooth hardware is optional
for ordinary phone play.

## Build

For new releases from canonical source, follow
[Preview/Dev publication](https://github.com/Dash1971/maia-chess-android/blob/preview/docs/PREVIEW_RELEASING.md).
Use the established operator-led release process and existing signing host.
The proposed automatic publisher is deferred; no new workflow or credential is
required. Preserve all Preview qualification and download checks.

For current development, use the canonical repository's
[`preview` branch](https://github.com/Dash1971/maia-chess-android/tree/preview)
and [contributor instructions](https://github.com/Dash1971/maia-chess-android/blob/preview/CONTRIBUTING.md).
Keep Preview and Stable packaging, signing and release qualification separate;
the channel-build migration is tracked in
[#139](https://github.com/Dash1971/maia-chess-android/issues/139).

To reproduce an older Preview APK, check out its exact source tag in this
repository and follow that tag's [release procedure](docs/RELEASING.md),
[reproducible-build instructions](REPRODUCIBLE_BUILDS.md) and
[model provenance](MODEL_PROVENANCE.md). Retain the existing shared SDK/cache,
disk-budget, model, reproduction and cleanup checks. Historical source remains
available; it is not a second place for new app development.

## Contribute and get help

[Report a Preview bug](https://github.com/Dash1971/maia-chess-android/issues)
with the version, Android/device details and a minimal PGN/FEN or reproduction.
[Testing Preview](docs/TESTING_PREVIEW.md) explains channel-specific reports.
Join the [Mobile Maia forum](https://mutechess.org/forum/mobile-maia) for discussion.
See [Contributing](CONTRIBUTING.md), the [architecture](docs/ARCHITECTURE.md),
[current Maia differences](docs/LICHESS_DIFFERENCES.md), [security reporting](SECURITY.md)
and [AGPL-3.0-only license](LICENSE).
