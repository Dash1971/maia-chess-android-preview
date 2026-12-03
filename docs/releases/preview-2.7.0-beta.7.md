# Preview 2.7.0-beta.7

Candidate **2.7.0-beta.7+2707**, December 3, 2026. Publication is pending.

This release carries the merged Preview Lichess-alignment stack through #359:

- Updated Chessground 11.1.0 and dartchess 0.15.0, with the approved offline artwork allowlist and existing Maia capabilities.
- One shared local game/clock owner and Lichess-based clock display, preserving drill timing and explicit resume behavior. Draw claims use the actual played history; mandatory endings retain checkmate precedence.
- Prevent duplicate takeback branches when a released save already represents the legacy JSON continuation in its PGN. Reuse the uniquely matching existing context and preserve its clock/annotations. For untouched archived saves, merge duplicate complete PGN subtrees with matching clocks/evaluations, retaining human annotations. Different clock contexts and new imports remain separate. Ambiguity follows the documented recovery boundary.
- Native move-tree ownership for analysis and variations, with preserved hold-arrow navigation, played-game protection, comments, symbols and clocks. Supported legacy saves convert on actual load; unsupported active checkpoints follow the documented Recent-only recovery/loss policy.
- Public PGN parsing APIs and a shared multi-game chooser/Analysis/Recent import flow. Imported explanations and symbols appear in existing notation. The temporary framing adapter remains documented until upstream fixes are released.
- Tap an existing Stockfish line to play its first legal move through the ordinary analysis handler. Review/editor/continuation handoffs preserve source ownership and viewing side.
- Refreshed Lichess terminology and US English, with the reviewed context adaptations preserved.

Earlier Preview features carry forward, including the 79M Maia model, endgame drills, offline scanner and Home recovery. Stable and Dev releases are unchanged. Broader convergence work remains tracked in #324; this release does not claim complete Lichess parity or measured scanner speed improvements.

## Upgrade and qualification

Exact-source CI, independent byte-identical Linux reproduction, established production signing, full ARM64/real-79M qualification, actual signed beta.6 upgrade, installed changed-feature checks and public-download verification are required before publication. See [storage and conversion boundaries](../session-storage.md) and [owner decisions](../LICHESS_DIFFERENCES.md) for recovery limitations. Host tests and emulator checks do not establish physical Bluetooth/camera/OEM acceptance.

The release operator reviews current dependencies/security and every imported Lichess inventory source in this cycle. [Dated review](preview-2.7.0-beta.7-upstream.md). Shared build helpers are assessed against Stable; no app promotion or store publication is included.

Install gold-icon Preview beside Stable: download the APK from the release, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview has separate app data; export PGNs to transfer games between channels.
