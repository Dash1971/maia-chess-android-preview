# Preview 2.7.0-beta.6

Candidate 2.7.0-beta.6+2706, December 2, 2026. Publication is pending.

- Return to on-screen play with one tap beside Home’s disconnected-board status. The preferred time control and saved games are preserved; connected-board setup and position safeguards remain.
- Board scanning shows actual processing stages, elapsed time and reassurance for long scans. Private local diagnostics record only fixed stages, durations and failure categories, with no photo, position, URI, token or raw exception data.
- Scanner/editor/analysis handoff follows the pinned Lichess flow: preserve editor metadata, carry the detected viewing side separately, normalize en passant for analysis/play, and drop impossible castling rights at full-FEN initialization.
- Reading failures keep the photo and localized message visible until Close or Back. Back stops polling and ignores late results while the native worker safely drains; busy re-entry explains that an earlier scan is finishing.
- Android gallery selection follows the pinned reference policy, including Photo Picker on Android16+ and an image-provider fallback.

Recognition models and inference/geometry algorithms are unchanged. This is progress and handoff work, not a measured speed improvement. Broader editor UI parity gaps remain documented in the [Lichess comparison](../BOARD_SCANNER_LICHESS_AUDIT.md). Earlier Preview features carry forward. Stable and Dev releases are unchanged.

Install gold-icon Preview beside Stable: download the APK from this release, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview has separate data; export PGNs to transfer games between channels.

## Qualification

Review of #304 headb79e4a0 and #305 head8dd0984 found no blocking defect. Static analysis,274 focused host tests,12 localization contracts and terminology checks pass. Thirteen pinned primary-source reference files were fetched and hash verified. Exact-source CI, independent Linux reproduction, signing, full native ARM64/79M tests, production-signed beta.5 upgrade and installed changed-feature checks remain required before publication.

See the [fresh upstream review](preview-2.7.0-beta.6-upstream.md). No shared build/CI/verification/cleanup helpers change. Stable2.6 has no scanner and retains its current Home; these feature changes await separate2.7 promotion, so no companion tooling PR applies.

Emulator qualification is not physical camera/Bluetooth acceptance or a Pixel latency/peak-memory benchmark. Existing Grand Kingdom acceptance remains passed. Scanner licensing follows the accepted Stable2.7 basis; formal store acceptance and Stable publication remain separate.
