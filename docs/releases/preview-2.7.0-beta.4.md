# Preview 2.7.0-beta.4

Published: **[2.7.0-beta.4+2704](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.4)**, December 1, 2026. GitHub timestamp:`2026-12-01T04:46:33Z`.

Drill setup and completed-game controls are clearer and safer to use.

- Show the selected goal and technique just below the drill picker, with one Maia rating label and a shorter clock caption. Start and Resume stay below the scrollable controls; very short screens can scroll the whole form.
- Use an **Include pawns** switch for the seven original mating drills, preserving existing saved choices. The two with-pieces collections always retain your own pawns.
- **Reset defaults** now resets drill setup choices while preserving saved games, sampling data and the resumable attempt’s original position, moves and clocks.
- Setup’s Home icon returns Home; Android Back retraces one route. Existing checkpoint protection remains.
- Results appear immediately. Retry, New position, Analysis Board, Save game and Drill menu become available after 1.5 seconds to prevent accidental taps. Outside taps and Android Back dismiss the popup immediately and leave the finished position visible.

All play uses the existing game screen and handlers. Earlier Preview features carry forward; Stable and Dev releases are unchanged.

Install the gold-icon Preview alongside Stable: download the APK below, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate data; export PGNs to move games between channels.

Exact-source qualification and public-download verification accompany `verification.zip` and `SHA256SUMS.txt`.

## Qualification

Source review found no blocking defect at PR #297 head5e3333c. Static analysis,205 focused drill/reset/result checks and77 localization checks pass. One initial invocation named a nonexistent localization test; that load error is retained and the four actual suites passed. All required qualification completed on frozen source `6d224c30939e7683eef103c7a717f835d83e8a66`.

No shared build/CI/helper change requires a companion: Stable has no drill setup or result screen and receives this feature only through separate2.7 promotion.

See the [dated upstream review](preview-2.7.0-beta.4-upstream.md).

## Final qualification

- Exact-source [CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46573624189) passed test/Android jobs. Independent Linux unsigned SHA-256: `388ffc4db9aa774a1334b71cd681305745d18907fe62432f3a7c67292c90a16f`, byte-identical to canonical CI.
- Signed APK SHA-256: `fa5ec9357ab6db3c141b7f5185ecc66a9d663c325ea902cd86f521d95cb4cc6b`; 460127811 bytes. Existing certificate: `cd6c07c4efacf52bcccb83009b522c1dcad4a171197505a486f0a58edb6f172e`. Package/version,79M model,3ABIs,16KiB alignment,artwork/license notices and byte-identical signature reconstruction passed.
- All 18 ARM64/79M native tests,27 promotion checks,3,000 chess positions and 512 variation trees passed.
- Actual signed beta.3 upgrade preserved UID,active/archive games,settings and a played drill. Installed checks verified reset/default/Resume preservation, sampling-file and game preservation, accessible setup layouts, real Maia reply/explicit save, grouped delayed result actions and safe dismissal. All 3 archive/restart fixtures passed.
- Actual public APK,verification ZIP and checksums matched GitHub digests and the qualified bytes; signer,payload/model and alignment were rechecked.

The first native continuation attempt read null before its initial checkpoint was ready. One unchanged-source affected rerun passed all original assertions; the failure is retained as a fixture-timing follow-up, with no permanent repair claimed.

## Cleanup and current status

Immediately after actual public-download verification, checked cleanup removed task bulk, APK/archive copies,virtual environment,emulator data and completed source checkouts on the primary Mac,Linux build host and signing Mac. The owned emulator,container and processes were stopped; shared tools/caches,keys and other work were preserved. Removed paths and before/after disk space are in compact cleanup receipts. No full model or release package archive is retained. Evidence is in the verified Mac mini archive at `/srv/macbook-archives/release-evidence`.

README/roadmap,channel table,drill feature/specification,Stable draft notes and release index were reconciled after publication. Stable/Dev releases remain unchanged; Stable #97 remains draft and issue #285 remains open after owner reopening. No shared tooling companion applies because Stable lacks these drill screens.

AOSP emulator qualification is not physical phone/tablet performance or new hardware acceptance. Existing Grand Kingdom acceptance remains passed. The scoped Preview upstream review is not a full Stable transitive Maven audit; accepted scanner licensing basis does not claim formal F-Droid approval.
