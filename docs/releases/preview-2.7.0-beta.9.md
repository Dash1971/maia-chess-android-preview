# Preview 2.7.0-beta.9

Published **2.7.0-beta.9+2709**, December 5, 2026.

This release publishes the reviewed batch integrated by #403, including #384, #385, #388, #391 and #397–#401, plus #402/#404 follow-ups:

- Open Home on launch and keep interrupted games in Recent games as Incomplete.
- Keep Analysis in memory; save Recent Review changes at screen boundaries only when content changes. Existing beta.8 Analysis state is intentionally discarded, without conversion. Saved games and preferences remain supported.
- Open imported games from Recent in Game review, keep imported results neutral and preserve duplicate identity after unedited open/Back.
- Keep Maia models available under storage pressure, show save errors and allow ordinary Home/Back exits without waiting for a successful save. The last successful save remains available after failure.
- Use Lichess focus handling for game/drill pause and resume, retain queued premoves and recheck draw eligibility when claimed.
- Keep in-app PGN imports; remove external PGN Open-with/Share intake. Preserve editor en passant selection.
- Keep engine labels complete at large text sizes and identify insufficient-material positions correctly.

The 79M Maia model, board support and Preview identity remain unchanged. Stable/Dev app publication and Stable 2.7 promotion remain separate. See [storage policy](../session-storage.md) and [owner decisions](../LICHESS_DIFFERENCES.md).

## Qualification

Exact-source CI passed. Canonical and independent Linux APKs match byte for byte. Production signature/reconstruction, package/version, 79M model, filtered artwork/notices, permissions, three ABIs and 16 KiB alignment pass. All 18 real-79M ARM64 native tests, 27 promotion cases, 3000 positions and 512 variation trees pass. Actual signed beta.8 upgrade preserved games, settings and a played drill; three canonical saved-game fixtures and both original legacy JSON fixtures passed Recent restoration and restart. Installed PGN/annotation/PV/editor, memory-only Analysis, 2204-ply import, real write-failure Home/last-good recovery, large-font material/label display, 250-game near-limit import, interrupted atomic import and process-changing restart checks pass. Operator failures are retained separately; source and app test timeouts were unchanged. Public-download verification and immediate all-host cleanup are complete.

Source: `c601bafb8cb0b53ab2dab6057b94a92744d41b0b`. [Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/47478219641). Signed APK SHA-256: `e91646c01f91d1dc33e15088dfa46a016c4f8eb4a97709599463ee21cafc6dd7`. `verification.zip` contains compact evidence; `SHA256SUMS.txt` covers APK/evidence.

## Install Preview

Download `Mobile-Maia-Preview-v2.7.0-beta.9.apk` from the release assets, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Gold-icon Preview installs beside Stable with separate app data; export PGNs to transfer games between channels.

[Dependency/upstream review](https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/releases/preview-2.7.0-beta.9-upstream.md). Emulator checks do not establish physical Bluetooth/camera/OEM acceptance.

## Public download and cleanup

The actual public APK matched the qualified hash, established signer, 79M/model/artwork/notices/payload, permissions and 16 KiB alignment. [Public receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.9/public-download-verification.json) and [cleanup receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.9/cleanup-complete.json). Checked cleanup immediately removed task-owned build output, APK/archive copies, virtual environment, emulator data, container and completed release checkouts on all three hosts, before documentation CI. Removed paths and free space are retained in compact evidence, archived on the verified Mac mini. No full model/APK archives are retained; shared SDKs/caches, signing keys and other chats are preserved.

Stable and Dev publications remain unchanged. This release changes no shared build mechanics. Existing Stable tooling companions #106/#107/#120 retain their separate scope; current Stable restore/external-PGN policy remains until planned app promotion.
