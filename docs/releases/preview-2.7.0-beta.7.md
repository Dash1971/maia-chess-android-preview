# Preview 2.7.0-beta.7

Published **[2.7.0-beta.7+2707](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.7)**, December 4, 2026. GitHub timestamp: `2026-12-03T15:57:26Z`.

This release carries the merged Preview Lichess-alignment stack through #359:

- Updated Chessground 11.1.0 and dartchess 0.15.0, with the approved offline artwork allowlist and existing Maia capabilities.
- One shared local game/clock owner and Lichess-based clock display, preserving drill timing and explicit resume behavior. Draw claims use the actual played history; mandatory endings retain checkmate precedence.
- Prevent duplicate takeback branches when a released save already represents the legacy JSON continuation in its PGN. Reuse the uniquely matching existing context and preserve its clock/annotations. For untouched archived saves, merge duplicate complete PGN subtrees with matching clocks/evaluations, retaining human annotations. Different clock contexts and new imports remain separate. Ambiguity follows the documented recovery boundary.
- Native move-tree ownership for analysis and variations, with preserved hold-arrow navigation, played-game protection, comments, symbols and clocks. Supported legacy saves convert on actual load; unsupported active checkpoints follow the documented Recent-only recovery/loss policy.
- Public PGN parsing APIs and a shared multi-game chooser/Analysis/Recent import flow. Imported explanations and symbols appear in existing notation. The temporary framing adapter remains documented until upstream fixes are released.
- Tap an existing Stockfish line to play its first legal move through the ordinary analysis handler. Review/editor/continuation handoffs preserve source ownership and viewing side.
- Refreshed Lichess terminology and US English, with the reviewed context adaptations preserved.

Earlier Preview features carry forward, including the 79M Maia model, endgame drills, offline scanner and Home recovery. Stable and Dev releases are unchanged. Broader convergence work remains tracked in #324; this release does not claim complete Lichess parity or measured scanner speed improvements.

<a id="upgrade-and-qualification"></a>

## Verification

Canonical CI and independent Linux APKs matched byte for byte. Established production signing, signature reconstruction, package/version/79M payload, artwork/notices, permissions, all three ABIs and 16 KiB alignment passed. All 18 real-79M ARM64 native tests, 27 promotion cases, 3000 chess positions and 512 variation trees passed. Actual signed beta.6 upgrade and installed changed-feature checks passed, with supported legacy conversion verified through archive/restart fixtures.

Qualification caught and fixed two legacy-save duplication cases before publication: reattaching an already represented JSON continuation, and repeated complete lines embedded in untouched old archives. Regression tests cover both, preserve distinct clocks/evaluations and leave new imports/native contexts unchanged. All required checks were repeated on this exact corrected source. Compact evidence records original failures, operator corrections and unchanged-source Maven rate-limit retries.

Source: `c4a7be24020473d7d45aeef1c4304187365e84af`. [Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/47137311843). Signed APK SHA-256: `dd0d01e26d51c179606e43fb0df5fff26d4a6384f4d27db4c3a8a32b5d490d10`. Compact qualification and fresh upstream review are in `verification.zip`; `SHA256SUMS.txt` covers the APK and evidence.

## Public download and cleanup

Actual public downloads matched qualified APK/evidence hashes, checksums, signer, model/payload and alignment. Immediately afterward, checked cleanup removed task-owned build/APK/archive copies, virtual environment, emulator data, container and completed source checkouts on all three hosts, before this documentation pass. Receipts retain removed paths and before/after disk space; compact evidence is retained separately for verified Mac mini archival. No full model or APK archives are retained. Shared tools/caches, signing keys and other chats were preserved.

Stable and Dev releases are unchanged. Stable tooling #106 remains open with identical executable helpers; its test/dependency CI passes. Shared US English documentation differences have companion #107. Stable verifier companion #120 remains open; all 189 local tool tests pass and the canonical-PGN/clock helpers and regressions match Preview #361. Stable preserves its existing result assertions. Legacy native-tree conversion fixes have no Stable 2.6 counterpart before promotion. Preview-only native fixture changes do not apply to Stable’s pre-promotion UI/tree/clock behavior. No Stable promotion or store publication is included.

See [storage and conversion boundaries](../session-storage.md), the [owner decisions](../LICHESS_DIFFERENCES.md), and the [dated dependency/upstream review](preview-2.7.0-beta.7-upstream.md). Emulator qualification does not establish physical Bluetooth/camera/OEM acceptance.

## Install Preview

Download `Mobile-Maia-Preview-v2.7.0-beta.7.apk` from the release assets. In Obtainium, add `https://github.com/Dash1971/maia-chess-android-preview` and enable prereleases. Gold-icon Preview installs beside Stable and has separate app data; export PGNs to transfer games between channels.

[Public-download receipt](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.7/public-download-verification.json) · [Cleanup receipts](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.7/cleanup-verification.json).
