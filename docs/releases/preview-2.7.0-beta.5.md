# Preview 2.7.0-beta.5

Candidate 2.7.0-beta.5+2705, December 1, 2026. Publication is pending.

The redesigned Home screen is included in this build.

- Play settings sit together in one card: side, Maia strength, time control and Start game.
- Analysis Board and Recent games have full-width shortcuts; Endgame drills and Scan board are directly accessible below them.
- Settings and Bluetooth stay in the footer. Bluetooth opens a scrollable connection sheet with status, battery, board selection and the existing motor-setup confirmation.
- Reconnect, Choose another board and Play in app remain available during connection problems. Start retains all board-readiness and position checks.
- Portrait, landscape, tablet and large-text layouts adapt without changing gameplay.

Earlier Preview features carry forward. Stable and Dev are unchanged.

Install the gold-icon Preview alongside Stable: download the APK from this release, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate data; export PGNs to move games between channels.

## Qualification

Source review at PR #300 head `999cb854b9f5ec1944ad9aeab8b6174560fb339e` found no blocking defect. Static analysis and 269 focused tests passed, including Home layouts, scanner entry, board connection/recovery, session safety, promotion and localized play controls. Exact-source CI, independent Linux reproduction, production signing, full ARM64/79M native tests and actual signed beta.4 upgrade remain required before publication. Installed checks must verify the new Home in the production APK.

See the [fresh dated upstream review](preview-2.7.0-beta.5-upstream.md). No shared build/CI/helper changes require a companion PR: Stable 2.6 lacks these drill/scanner shortcuts and receives the Home feature through separate 2.7 promotion. Existing shared release helpers are unchanged.

## Limits

Emulator checks do not establish physical Bluetooth, motor, phone or tablet acceptance. Existing Grand Kingdom user acceptance remains passed. Scanner licensing follows the accepted Stable 2.7 basis; formal F-Droid acceptance and Stable publication remain separate.
