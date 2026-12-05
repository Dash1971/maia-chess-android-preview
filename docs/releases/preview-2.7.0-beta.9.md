# Preview 2.7.0-beta.9

Candidate **2.7.0-beta.9+2709**, December 5, 2026. Published Preview remains beta.8 until qualification and publication succeed.

This release publishes the reviewed batch integrated by #403, including #384, #385, #388, #391 and #397–#401, plus #402/#404 follow-ups:

- Open Home on launch and keep interrupted games in Recent games as Incomplete.
- Keep Analysis in memory; save Recent Review changes at screen boundaries only when content changes. Existing beta.8 Analysis state is intentionally discarded, without conversion. Saved games and preferences remain supported.
- Open completed PGN imports in Game review, keep imported results neutral in Recent and preserve duplicate identity after unedited open/Back.
- Keep Maia models available under storage pressure, show save errors and allow ordinary Home/Back exits without waiting for a successful save. The last successful save remains available after failure.
- Use Lichess focus handling for game/drill pause and resume, retain queued premoves and recheck draw eligibility when claimed.
- Keep in-app PGN imports; remove external PGN Open-with/Share intake. Preserve editor en passant selection.
- Keep engine labels complete at large text sizes and identify insufficient-material positions correctly.

The 79M Maia model, board support and Preview identity remain unchanged. Stable/Dev app publication and Stable 2.7 promotion remain separate. See [storage policy](../session-storage.md) and [owner decisions](../LICHESS_DIFFERENCES.md).

## Qualification

Require exact-source Linux CI and independent byte-identical Linux reproduction; production signing, reconstruction and payload checks; all ARM64 real-79M native tests; actual signed beta.8 upgrade preserving games/settings under the approved Home-first and memory-only Analysis policies; and installed changed-feature checks. After publication, verify the actual public APK and immediately clean every task-owned build/test/signing host. Physical Bluetooth/camera/OEM acceptance is not established by an emulator.

See [dependency/upstream review](preview-2.7.0-beta.9-upstream.md).

## Install Preview

After publication, download `Mobile-Maia-Preview-v2.7.0-beta.9.apk` from the release assets, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Gold-icon Preview installs beside Stable with separate app data; export PGNs to transfer games between channels.
