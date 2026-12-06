# Preview 2.7.0-beta.10

Published **2.7.0-beta.10+2710**, targeting Stable 2.7.1.

- Recover camera photos after Android closes the background app.
- Show imported PGN results that appear only in the moves.
- Use the current line’s move history for repetition-aware Stockfish analysis.
- Clarify About credits and bundled license information.

Recovered photos open only while Home is still idle. Starting a game or opening
Settings takes priority. This does not recover interrupted PGN file operations;
that pre-existing limitation is tracked separately in #420.

The Preview package, gold icon, full 79M model and established signer are unchanged.
Install over public beta.9. The private 2.8.0-test.1 APK used a higher version code;
that testing installation cannot upgrade in place to this 2.7 release.

## Qualification

Exact-source [CI](https://github.com/Dash1971/maia-chess-android-preview/actions/runs/47712687436) passed: 3,097 host tests, 40 Preview policy tests, 12 Stable policy checks and 182 release-tool tests. All 16 real-79M ARM64 native tests pass. The native premove fixture now waits for enabled input and distinguishes a restarted initial inference from the next turn; production code and assertions are unchanged.

Canonical and independent Linux unsigned APKs match exactly. Signature reconstruction, established signer, package/version, model/artwork/notices, permissions, three ABIs and 16 KiB alignment pass. Actual signed beta.9 upgrade preserves games/settings/clocks and a played drill. Camera process-death/once-only recovery, 64-square photo recognition/editor handoff, imported results, About credits and repetition-aware Stockfish checks pass in the signed candidate. Emulator results do not establish physical camera/OEM acceptance.

Source: `f19aa19be4940c54421f17cef4ad55914cde802b`. Signed APK SHA-256: `739012639258fcf57e6364c6774b11b1b18ee7a0da12a8c35f4d0fd8fef9cb74`.

[Actual public download](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.10/public-download-verification.json) matches the qualified hash, signer and payload. [All-host cleanup](https://github.com/Dash1971/maia-chess-android-preview/releases/download/v2.7.0-beta.10/cleanup-complete.json) removed task-owned intermediates, APK copies, emulator data, container and completed Linux clone before this documentation follow-up. Shared tools/caches, keys, source and other chats are preserved. No shared build mechanics changed.

[Stable 2.7.1 promotion #129](https://github.com/Dash1971/maia-chess-android/pull/129) is draft, including the newer F-Droid screenshot gallery. Stable publication remains pending phone testing and its own qualification.

[Dependency and upstream review](preview-2.7.0-beta.10-upstream.md).
