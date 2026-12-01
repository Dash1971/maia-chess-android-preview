# Preview 2.7.0-beta.5

Published **[2.7.0-beta.5+2705](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.5)**, December 1, 2026. GitHub timestamp: `2026-12-01T07:44:00Z`.

The redesigned Home screen is included in this build.

- Play settings sit together in one card: side, Maia strength, time control and Start game.
- Analysis Board and Recent games have full-width shortcuts; Endgame drills and Scan board are directly accessible below them.
- Settings and Bluetooth stay in the footer. Bluetooth opens a scrollable connection sheet with status, battery, board selection and the existing motor-setup confirmation.
- Reconnect, Choose another board and Play in app remain available during connection problems. Start retains all board-readiness and position checks.
- Portrait, landscape, tablet and large-text layouts adapt without changing gameplay.

Earlier Preview features carry forward. Stable and Dev are unchanged.

Install the gold-icon Preview alongside Stable: download the APK from this release, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate data; export PGNs to move games between channels.

## Verification

Exact-source CI and independent Linux APK builds matched byte for byte. Production signing, signer continuity, signature reconstruction, package/version/model/payload, approved artwork/notices, three ABIs and 16 KiB alignment passed. Full ARM64 tests passed with the real 79M model; expanded chess/variation oracles and promotion checks also passed.

An actual signed beta.4 upgrade preserved games, settings and the played drill. The new Home was checked in the production-signed APK: portrait, landscape, tablet and large text; direct Analysis, Recent games, drills and scanner entry; Settings, Bluetooth sheet and on-screen recovery.

Source: `a44066147893007a864065ea4379da47de26031d`. [Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46596583927). APK SHA-256: `eb8ba7490ff700cefaf3427b406ca82624cf5643587a34cb7ccc2b8993cb0ba4`. `verification.zip` contains compact qualification evidence; `SHA256SUMS.txt` covers the APK and evidence.

Emulator checks do not establish physical Bluetooth or phone/tablet performance acceptance. Existing Grand Kingdom user acceptance remains passed. Stable, Dev and store publication are unchanged.

## Qualification and cleanup record

PR #300 was reviewed and merged; release preparation #301 qualified frozen source `a44066147893007a864065ea4379da47de26031d`. Static analysis and 269 focused checks passed. [CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46596583927) passed test and Android jobs; independent Linux unsigned SHA-256 `cd506a451303b9e69efabf82023668fb6509cd3fb29e7ee7a6c5d5f044505e17` matched exactly. Signed APK SHA-256 `eb8ba7490ff700cefaf3427b406ca82624cf5643587a34cb7ccc2b8993cb0ba4`.

All 18 native ARM64/79M checks, 27 promotion cases, 3,000 chess positions and 512 variation trees passed. The actual signed beta.4 upgrade preserved UID, ordinary active/archive games, settings and the played drill; three archive/restart fixtures passed. Installed Home checks verified the actual changed production UI and all shortcuts, including Bluetooth discovery and return to on-screen play.

The initial native run passed 15 core cases and failed one stale lookup for the removed Home switch. The repaired check opens the new connection sheet and verifies the same board-mode-off/zero-connection rule; its affected rerun passed. Production app source was unchanged. The test repair is committed in [PR #302](https://github.com/Dash1971/maia-chess-android-preview/pull/302) so future runs retain it; Stable keeps its existing UI and needs no selector port. Failure logs and the repair patch are retained.

The installed Home driver initially expected Allow while Android rendered ALLOW. Case-insensitive matching selected the same permission action on the test emulator; the affected Home checks were repeated with unchanged app source. The initial diagnostic and repair receipt are retained.

The actual public APK, evidence ZIP and checksum list matched the qualified bytes and GitHub asset digests. Signer, payload/model and alignment were rechecked. Immediately afterward, checked cleanup removed owned bulk/APKs/archives, virtual environment, emulator data, container and completed source checkouts on all three hosts. Shared caches, SDKs, signing keys and other chats were preserved. Compact receipts record removed paths and before/after disk space; no full models or release packages are archived. Compact evidence is retained in the verified Mac mini archive.

README/roadmap, Home/drill/scanner guides, channel status, Stable2.7 draft notes and release index were reconciled. Stable2.6.0, Dev2.6.0-alpha.2-dev and Stable#97 remain unchanged. No shared tooling companion applies to this feature; Stable2.7 promotion is separate.

See the [December 1 upstream review](preview-2.7.0-beta.5-upstream.md), including dated upgrade/deferral decisions and unavailable vendor-feed coverage.
