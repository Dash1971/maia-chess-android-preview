# Build channels

| Channel | Package | Model | Distribution |
| --- | --- | --- | --- |
| Stable | com.dash1971.maia_chess | 79M | [Stable releases](https://github.com/Dash1971/maia-chess-android/releases); F-Droid and Zapstore have separate delivery states. |
| Preview | com.dash1971.maia_chess.preview | 79M | [Preview prereleases](https://github.com/Dash1971/maia-chess-android-preview/releases), gold icon. |
| Dev | com.dash1971.maia_chess.preview.dev | 5M | [Dev prereleases](https://github.com/Dash1971/maia-chess-android-preview-dev/releases), red icon and development signing. |

Channels install side by side with separate data. PGN transfers games and
supported annotations, not preferences, sampling captures or live clock/motor
checkpoints. Consult the release body for that artifact's features and limits.

Develop features, localization and fixes in Preview, then promote reviewed work
to Stable through a separate PR. A Stable hotfix needs an explicit owner reason.
The #428/#433 tooling/docs cleanup goes to Stable in the next promotion; keep its
USER_GUIDE.md, store metadata, changelogs and channel-specific release gates.
Preview/Dev publication does not authorize Stable, F-Droid or Zapstore publication.

[Releasing](RELEASING.md) owns Preview/Dev builds and cleanup. Stable's
[release procedure](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md)
is authoritative for its channel.
