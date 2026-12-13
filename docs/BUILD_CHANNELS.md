# Build channels

| Channel | Package | Model | Distribution |
| --- | --- | --- | --- |
| Stable | com.dash1971.maia_chess | 79M | [Stable releases](https://github.com/Dash1971/maia-chess-android/releases); F-Droid and Zapstore have separate delivery states. |
| Preview | com.dash1971.maia_chess.preview | 79M | [Preview prereleases](https://github.com/Dash1971/maia-chess-android-preview/releases), gold icon. |
| Dev | com.dash1971.maia_chess.preview.dev | 5M | [Dev prereleases](https://github.com/Dash1971/maia-chess-android-preview-dev/releases), red icon and development signing. |

Channels install side by side with separate data. PGN transfers games and
supported annotations, not preferences, sampling captures or live clock/motor
checkpoints. Consult the release body for that artifact's features and limits.

Source, issues, feature PRs and current documentation now live in
[the canonical repository](https://github.com/Dash1971/maia-chess-android).
Develop features, localization and fixes on its `preview` branch; Stable `main`
receives tested Preview changes after explicit promotion approval. This repository
retains Preview build releases and historical source/discussions. Existing
packages, icons, models, signing keys, data separation and update URLs are retained.
The branch name does not select Android packaging; canonical channel-build and
publication setup is tracked in
[#139](https://github.com/Dash1971/maia-chess-android/issues/139).
Preview/Dev publication does not authorize Stable, F-Droid or Zapstore publication.

[Releasing](RELEASING.md) owns Preview/Dev builds and cleanup. Stable's
[release procedure](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md)
is authoritative for its channel.

## Published canonical-source Preview

[2.9.0-beta.1 / code 2901](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.9.0-beta.1) is published from canonical
`preview` source `9c609b9049142afca71f1b53f7118b5db9afe9ca`. The original
signer/package/model and existing update feed are retained. Actual public
download and qualification are verified; task-owned bulk output is retired.
See its BUILD_VERIFICATION.json for tested scope and limits, and the canonical
[current channel status](https://github.com/Dash1971/maia-chess-android/blob/preview/docs/BUILD_CHANNELS.md).
Dev and Stable releases remain separate.
