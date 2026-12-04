# Preview 2.7.0-beta.8

Candidate **2.7.0-beta.8+2708**, December 4, 2026. The published release remains beta.7 until qualification and publication succeed.

This release carries the reviewed bug-fix batch from #363, #365 and #374–#379:

- Repair legacy JSON takeback conversion, including reported promotion/takeback saves, without repeating the played line or losing clocks and notes.
- Keep play usable after save failures, preserve unreadable saves for recovery, and improve startup/reset/retry handling.
- Fix PGN document decoding, framing and collection limits, progress/cancellation behavior, and Review for unfinished imported games.
- Correct Analysis variation editing, position admission, source checkpoints and Back navigation.
- Preserve useful electronic-board connection errors and provide permission-recovery actions.
- Correct graph phase labels and the batch's gameplay, clock, drill and small-screen UI regressions.

The 79M Maia model, supported boards and channel identities remain unchanged. App fixes are developed in Preview first; Stable 2.7 promotion remains separate. No Stable or Dev publication is included. Broader Lichess convergence and any genuinely unresolved decisions remain tracked in the existing owner register.

## Qualification

Before publication require exact-source CI and canonical Linux build, independent byte-identical Linux reproduction, established production signing/reconstruction/payload checks, full ARM64 real-79M native suite, actual signed beta.7 upgrade with games/settings preserved, and installed changed-feature checks. Verify the actual public download and immediately clean every task-owned build/test/signing host. Host/emulator checks do not establish physical Bluetooth/camera/OEM acceptance.

See [upstream/dependency review](preview-2.7.0-beta.8-upstream.md), [storage and recovery limits](../session-storage.md), and [owner decisions](../LICHESS_DIFFERENCES.md).

## Install Preview

After publication, download `Mobile-Maia-Preview-v2.7.0-beta.8.apk` from the release assets, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Gold-icon Preview installs beside Stable and uses separate app data; export PGNs to transfer games between channels.
