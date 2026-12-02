# Preview 2.7.0-beta.6

Published **[2.7.0-beta.6+2706](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.6)**, December 2, 2026. GitHub timestamp: `2026-12-02T07:52:26Z`.

- Return to on-screen play with one tap beside Home’s disconnected-board status. The preferred time control and saved games are preserved; connected-board setup and position safeguards remain.
- Board scanning shows actual processing stages, elapsed time and reassurance for long scans. Private local diagnostics record only fixed stages, durations and failure categories, with no photo, position, URI, token or raw exception data.
- Scanner/editor/analysis handoff follows the pinned Lichess flow: preserve editor metadata, carry the detected viewing side separately, normalize en passant for analysis/play, and drop impossible castling rights at full-FEN initialization.
- Reading failures keep the photo and localized message visible until Close or Back. Back stops polling and ignores late results while the native worker safely drains; busy re-entry explains that an earlier scan is finishing.
- Android gallery selection follows the pinned reference policy, including Photo Picker on Android16+ and an image-provider fallback.

Recognition models and inference/geometry algorithms are unchanged. This is progress and handoff work, not a measured speed improvement. Broader editor UI parity gaps remain documented in the [Lichess comparison](https://github.com/Dash1971/maia-chess-android-preview/blob/main/docs/BOARD_SCANNER_LICHESS_AUDIT.md). Earlier Preview features carry forward. Stable and Dev releases are unchanged.

Install gold-icon Preview beside Stable: download the APK from this release, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview has separate data; export PGNs to transfer games between channels.

## Verification

Canonical CI and independent Linux APK builds matched byte for byte. Production signing, signer continuity, signature reconstruction, package/version/model/payload, approved artwork/notices, unchanged permissions, three ABIs and 16KiB alignment passed. All 18 ARM64/real 79M native cases, 27 promotion cases, 3000 chess positions and 512 variation trees passed, plus 69 scanner JVM checks with the production pipeline and pinned generated fixtures.

Actual signed beta.5 upgrade preserved games, settings and the played drill. Installed checks covered Home’s one-tap return to on-screen play, scanner source/result/error paths, orientation and analysis handoff, local diagnostics privacy, and archive/restart fixtures. Generated fixtures are integration checks; physical camera/OEM provider acceptance and Pixel speed/peak-memory measurements remain separate.

Source: `639dd06020921e7b00664adb75d7ee7a4032621e`. [Exact-source CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/46826554904). Signed APK SHA-256: `d667686c40019440e6f42ac7277d245bb4dd2a3c07820d953b32b9d5dc9e0069`. `verification.zip` contains compact qualification and the fresh upstream review; `SHA256SUMS.txt` covers the APK and evidence.

## Operator outcomes and cleanup

The original CI test job failed an unchanged artwork fixture race; one unchanged-source retry passed. The incomplete first fixture repair also failed CI. The corrected explicit two-image fixture passed 16 local tests in each repository and both full CI runs, then merged in Preview #307 and Stable #101. Production app code and timeouts were unchanged. Their test spans are identical.

The emulator startup System UI dialog blocked preflight before app tests; normal Wait and a fresh health check cleared it. All 18 native tests then passed. The extra JVM check initially rejected the container alias for host-owned scratch; its corrected absolute host invocation passed 69 checks using the existing Java/Kotlin cache. Failed receipts and the successful affected checks are retained; the APK build was not repeated. UI-driver corrections for exact route labels, collapsed-control semantics and a merged dropdown hit region are retained separately from product checks.

Actual public downloads matched qualified bytes, checksums, signer, model/payload and alignment. Immediately afterward, checked cleanup removed owned build/APK/archive copies, virtual environment, emulator data, container and completed source checkouts on all three hosts, preserving other chats, shared caches/SDKs and signing keys. Cleanup receipts retain removed paths and before/after space; compact evidence is archived on the verified Mac mini, with no full models or release packages retained.

README/roadmap, affected guides, channel status, indexes and Stable 2.7 draft notes were reconciled after cleanup. Stable 2.6.0, Dev 2.6.0-alpha.2-dev and Stable #97’s draft/head remain unchanged. The shared test-only companion does not promote or publish Stable. See the [December 2 upstream review](preview-2.7.0-beta.6-upstream.md).
