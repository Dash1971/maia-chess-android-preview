# Preview 2.7.0-beta.8

Published **2.7.0-beta.8+2708**, December 4, 2026.

This release carries the reviewed bug-fix batch from #363, #365 and #374–#379:

- Repair legacy JSON takeback conversion, including reported promotion/takeback saves, without repeating the played line or losing clocks and notes.
- Keep play usable after save failures, preserve unreadable saves for recovery, and improve startup/reset/retry handling.
- Fix PGN document decoding, framing and collection limits, progress/cancellation behavior, and Review for unfinished imported games.
- Correct Analysis variation editing, position admission, source checkpoints and Back navigation.
- Preserve useful electronic-board connection errors and provide permission-recovery actions.
- Correct graph phase labels and the batch's gameplay, clock, drill and small-screen UI regressions.

The 79M Maia model, supported boards and channel identities remain unchanged. App fixes are developed in Preview first; Stable 2.7 promotion remains separate. No Stable or Dev publication is included. Broader Lichess convergence and any genuinely unresolved decisions remain tracked in the existing owner register.

## Qualification

Canonical and independent Linux APKs match byte for byte. Production signing, reconstruction, payload/model/artwork/permissions, three ABIs and 16 KiB alignment pass. All 18 real-79M ARM64 native tests, 27 promotion cases, 3000 positions and 512 variation trees pass. Actual signed beta.7 upgrade preserves native game/drill state and settings; reported legacy JSON takeback fixtures and installed import/navigation/storage checks pass. Public-download verification and immediate all-host cleanup are complete. Original fixture and rate-limit failures are retained separately; no failed candidate was published.

Source: `9ec91355db732e029560d7a59842845a74a2d4fc`. [Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/47306344324). Signed APK SHA-256: `f1b06930eba9384ae1e2a2cacff00c8a31916fdc90f31dcecbfa4bdc780f6107`. `verification.zip` contains compact evidence; `SHA256SUMS.txt` covers APK/evidence.

See [storage and recovery limits](../session-storage.md) and [owner decisions](../LICHESS_DIFFERENCES.md).

## Install Preview

Download `Mobile-Maia-Preview-v2.7.0-beta.8.apk` from the release assets, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Gold-icon Preview installs beside Stable and uses separate app data; export PGNs to transfer games between channels.

[Dependency/upstream review](https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/releases/preview-2.7.0-beta.8-upstream.md). Emulator checks do not establish physical Bluetooth/camera/OEM acceptance.

## Public download and cleanup

The actual public APK matched the qualified hash, production signer, payload/model, permissions and 16 KiB alignment. [Public verification receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.8/public-download-verification.json). Checked cleanup immediately removed task-owned bulk, APK copies, virtual environment, emulator data, build container and completed release source checkouts on all three hosts, before this documentation pass. Receipts retain paths and before/after free space; compact evidence is archived on the verified Mac mini. No full model or APK archives are retained. Shared tools/caches, keys and other chats remain intact.

Stable and Dev app releases are unchanged. Shared dependency-fetch improvements are tracked separately in [Preview #382](https://github.com/Dash1971/maia-chess-android-preview/pull/382) and [Stable #121](https://github.com/Dash1971/maia-chess-android/pull/121); neither promotes app changes. Existing Stable tooling companions #106, #107 and #120 retain their separate scope.
