# Build channels and promotion status

Updated December 7, 2026 (JST). This page owns current Preview/Dev status.
Stable's own [channel and distribution status](https://github.com/Dash1971/maia-chess-android/blob/main/docs/BUILD_CHANNELS.md)
and [release procedure](https://github.com/Dash1971/maia-chess-android/blob/main/docs/RELEASING.md)
are authoritative for Stable publication.

| Channel | Published release | Package / model | Scope |
| --- | --- | --- | --- |
| Preview | [2.7.0-beta.10 / code2710](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.10) | `com.dash1971.maia_chess.preview`, gold icon, 79M | Camera recovery, movetext-only PGN results, repetition-aware Stockfish analysis and About credits; earlier 2.7 behavior retained. |
| Dev | [2.6.0-alpha.2-dev](https://github.com/Dash1971/maia-chess-android-preview-dev/releases) | `com.dash1971.maia_chess.preview.dev`, red icon, 5M | Historical snapshot retaining the former scanner prototype. Future builds follow current source policy. Automatic detailed tracing is Dev-only. |

Both install beside blue-icon Stable with separate app data. PGN transfers games
and supported annotations, not app preferences or live clock/motor state.

## Current source policy

Chessnut and Grand Kingdom are supported. Grand Kingdom has passed user
acceptance; custom-position continuation remains Chessnut-only. See the
[hardware testing table](../README.md#electronic-board-support) and
[Grand Kingdom acceptance record](ELECTRONIC_BOARD_GRAND_KINGDOM_26.md).
Pegasus is withdrawn from current source and Preview 2.6 because initialization
licensing and downstream redistribution remain unresolved; the
[support decision](decisions/2026-11-22-electronic-board-support.md) explains the distinction
from GPL-licensed protocol references. Older APKs retain their original payloads.

The former camera/image prototype remains withdrawn. [Preview 2.7 beta.1](BOARD_SCANNER_27.md) publishes Open Board Scanner with Home and Board Editor entry points after exact-source Android qualification. The scanner is also released in Stable 2.7 on its [accepted disclosed basis](decisions/2026-11-30-board-scanner-stable.md). See the [roadmap](../README.md#roadmap).

## Development and promotion

Develop app features, bug fixes, localization, refactoring and their canonical
tests in Preview, then bring the reviewed work to Stable through promotion.
Do not routinely open duplicate Stable app PRs. A separate Stable hotfix needs
an explicit reason and owner approval. Reconcile older Stable app drafts when
preparing promotion rather than landing overlapping fixes independently.
Applicable shared build, CI, verification and cleanup improvements still need
linked counterpart work under [the shared process](SHARED_BUILD_PROCESS.md).
This policy changes neither channel's release gates nor its published version.

## Release instructions

Follow [Preview/Dev releasing](RELEASING.md). Official Preview requires its full
exact-source qualification, independent Linux reproduction, signing, installed
Android/upgrade checks and published-download verification. Dev follows the
separate lightweight procedure and identity. Both require immediate owned-output
cleanup at the point specified in their procedures.

[Testing Preview](TESTING_PREVIEW.md#from-preview-to-stable) explains promotion.
[Stable 2.7.0](https://github.com/Dash1971/maia-chess-android/releases/tag/v2.7.0) is published on GitHub and Zapstore after separate exact-source qualification and promotes the reviewed Preview beta.9 behavior. F-Droid publication is pending; see [Stable distribution status](https://github.com/Dash1971/maia-chess-android/pull/122#issuecomment-7435635923). Dev remains unchanged.
See [release records](releases/README.md) and [historical channel records](releases/HISTORY.md)
for dated evidence.

<details>
<summary>Earlier section links</summary>

- <a id="beta14-baseline-for-stable-24"></a>[Beta.14 baseline for Stable 2.4](releases/HISTORY.md#beta14-baseline-for-stable-24)
- <a id="dev-260-alpha2-publication"></a>[Dev 2.6.0-alpha.2 publication](releases/HISTORY.md#dev-260-alpha2-publication)
- <a id="dev-limitations"></a>[Dev limitations](releases/HISTORY.md#dev-limitations)
- <a id="grand-kingdom-owner-feedback--14-november-2026"></a>[Grand Kingdom owner feedback — 14 November 2026](releases/HISTORY.md#grand-kingdom-owner-feedback--14-november-2026)
- <a id="historical-channel-records"></a>[Historical channel records](releases/HISTORY.md#historical-channel-records)
- <a id="opening-variety-candidate-for-stable-24-historical"></a>[Opening-variety candidate for Stable 2.4 (historical)](releases/HISTORY.md#opening-variety-candidate-for-stable-24-historical)
- <a id="preview-240-beta1-publication-record"></a>[Preview 2.4.0-beta.1 publication record](releases/HISTORY.md#preview-240-beta1-publication-record)
- <a id="preview-240-beta10-publication-record"></a>[Preview 2.4.0-beta.10 publication record](releases/HISTORY.md#preview-240-beta10-publication-record)
- <a id="preview-240-beta11-publication-record"></a>[Preview 2.4.0-beta.11 publication record](releases/HISTORY.md#preview-240-beta11-publication-record)
- <a id="preview-240-beta12-publication-record"></a>[Preview 2.4.0-beta.12 publication record](releases/HISTORY.md#preview-240-beta12-publication-record)
- <a id="preview-240-beta13-publication-record"></a>[Preview 2.4.0-beta.13 publication record](releases/HISTORY.md#preview-240-beta13-publication-record)
- <a id="preview-240-beta14-publication-record"></a>[Preview 2.4.0-beta.14 publication record](releases/HISTORY.md#preview-240-beta14-publication-record)
- <a id="preview-240-beta15-publication-record"></a>[Preview 2.4.0-beta.15 publication record](releases/HISTORY.md#preview-240-beta15-publication-record)
- <a id="preview-240-beta2-publication-record"></a>[Preview 2.4.0-beta.2 publication record](releases/HISTORY.md#preview-240-beta2-publication-record)
- <a id="preview-240-beta3-publication-record"></a>[Preview 2.4.0-beta.3 publication record](releases/HISTORY.md#preview-240-beta3-publication-record)
- <a id="preview-240-beta4-publication-record"></a>[Preview 2.4.0-beta.4 publication record](releases/HISTORY.md#preview-240-beta4-publication-record)
- <a id="preview-240-beta5-publication-record"></a>[Preview 2.4.0-beta.5 publication record](releases/HISTORY.md#preview-240-beta5-publication-record)
- <a id="preview-240-beta6-publication-record"></a>[Preview 2.4.0-beta.6 publication record](releases/HISTORY.md#preview-240-beta6-publication-record)
- <a id="preview-240-beta7-publication-record"></a>[Preview 2.4.0-beta.7 publication record](releases/HISTORY.md#preview-240-beta7-publication-record)
- <a id="preview-240-beta8-publication-record"></a>[Preview 2.4.0-beta.8 publication record](releases/HISTORY.md#preview-240-beta8-publication-record)
- <a id="preview-240-beta9-publication-record"></a>[Preview 2.4.0-beta.9 publication record](releases/HISTORY.md#preview-240-beta9-publication-record)
- <a id="preview-250-beta1-publication"></a>[Preview 2.5.0-beta.1 publication](releases/HISTORY.md#preview-250-beta1-publication)
- <a id="preview-250-beta1-qualification"></a>[Preview 2.5.0-beta.1 qualification](releases/HISTORY.md#preview-250-beta1-qualification)
- <a id="preview-250-beta10-qualification"></a>[Preview 2.5.0-beta.10 qualification](releases/HISTORY.md#preview-250-beta10-qualification)
- <a id="preview-250-beta11-qualification"></a>[Preview 2.5.0-beta.11 qualification](releases/HISTORY.md#preview-250-beta11-qualification)
- <a id="preview-250-beta2-qualification"></a>[Preview 2.5.0-beta.2 qualification](releases/HISTORY.md#preview-250-beta2-qualification)
- <a id="preview-250-beta3-qualification"></a>[Preview 2.5.0-beta.3 qualification](releases/HISTORY.md#preview-250-beta3-qualification)
- <a id="preview-250-beta4-qualification"></a>[Preview 2.5.0-beta.4 qualification](releases/HISTORY.md#preview-250-beta4-qualification)
- <a id="preview-250-beta5-qualification"></a>[Preview 2.5.0-beta.5 qualification](releases/HISTORY.md#preview-250-beta5-qualification)
- <a id="preview-250-beta6-qualification"></a>[Preview 2.5.0-beta.6 qualification](releases/HISTORY.md#preview-250-beta6-qualification)
- <a id="preview-250-beta7-qualification"></a>[Preview 2.5.0-beta.7 qualification](releases/HISTORY.md#preview-250-beta7-qualification)
- <a id="preview-250-beta8-qualification"></a>[Preview 2.5.0-beta.8 qualification](releases/HISTORY.md#preview-250-beta8-qualification)
- <a id="preview-250-beta9-qualification"></a>[Preview 2.5.0-beta.9 qualification](releases/HISTORY.md#preview-250-beta9-qualification)
- <a id="preview-260-beta1-publication"></a>[Preview 2.6.0-beta.1 publication](releases/HISTORY.md#preview-260-beta1-publication)
- <a id="preview-260-beta10-publication"></a>[Preview 2.6.0-beta.10 publication](releases/HISTORY.md#preview-260-beta10-publication)
- <a id="preview-260-beta11-publication"></a>[Preview 2.6.0-beta.11 publication](releases/HISTORY.md#preview-260-beta11-publication)
- <a id="preview-260-beta12-publication"></a>[Preview 2.6.0-beta.12 publication](releases/HISTORY.md#preview-260-beta12-publication)
- <a id="preview-260-beta13-publication"></a>[Preview 2.6.0-beta.13 publication](releases/HISTORY.md#preview-260-beta13-publication)
- <a id="preview-260-beta2-publication"></a>[Preview 2.6.0-beta.2 publication](releases/HISTORY.md#preview-260-beta2-publication)
- <a id="preview-260-beta3-publication"></a>[Preview 2.6.0-beta.3 publication](releases/HISTORY.md#preview-260-beta3-publication)
- <a id="preview-260-beta4-publication"></a>[Preview 2.6.0-beta.4 publication](releases/HISTORY.md#preview-260-beta4-publication)
- <a id="preview-260-beta5-publication"></a>[Preview 2.6.0-beta.5 publication](releases/HISTORY.md#preview-260-beta5-publication)
- <a id="preview-260-beta6-publication"></a>[Preview 2.6.0-beta.6 publication](releases/HISTORY.md#preview-260-beta6-publication)
- <a id="preview-260-beta7-publication"></a>[Preview 2.6.0-beta.7 publication](releases/HISTORY.md#preview-260-beta7-publication)
- <a id="preview-260-beta8-publication"></a>[Preview 2.6.0-beta.8 publication](releases/HISTORY.md#preview-260-beta8-publication)
- <a id="preview-260-beta9-publication"></a>[Preview 2.6.0-beta.9 publication](releases/HISTORY.md#preview-260-beta9-publication)
- <a id="preview-acceptance"></a>[Preview acceptance](releases/HISTORY.md#preview-acceptance)
- <a id="release-instructions-1"></a>[Release instructions](releases/HISTORY.md#release-instructions-1)
- <a id="stable-24-promotion-boundary"></a>[Stable 2.4 promotion boundary](releases/HISTORY.md#stable-24-promotion-boundary)

</details>

<a id="27-preview-candidate"></a>

## Preview 2.7 beta.1 publication

[2.7.0-beta.1](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.1) publishes the four reviewed PRs (#283, #284, #286 and #287) through integration #288. Canonical and independent Linux APKs matched; signing/reconstruction, full ARM64/79M native, signed upgrade, installed feature checks and the actual public download passed. Build/test output was retired and APK/download copies removed before documentation CI. [Release evidence and limits](releases/preview-2.7.0-beta.1.md) records the exact source, hashes, maintainer direction and cleanup. Stable and Dev releases are unchanged.

## Preview 2.7 beta.2 publication

[2.7.0-beta.2](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.2) publishes #290 through release #291 after exact-source CI, matching independent Linux APKs, established signing/reconstruction, full ARM64/79M checks, actual signed beta.1 upgrade and installed drill checks. All owned bulk output was cleaned before documentation CI. [Evidence and cleanup](releases/preview-2.7.0-beta.2.md) record scope and limits. Stable and Dev publications are unchanged.

## Preview 2.7 beta.3 publication

[2.7.0-beta.3](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.3) publishes #294 through release #295. Exact-source CI, matching independent Linux APKs, established signing/reconstruction, all 18 ARM64/79M native tests, actual signed beta.2 upgrade and installed-feature checks passed. The existing PGN fixture clock failure was repaired with an identical Stable test-only companion #99; app code and test limits were preserved. Owned bulk output was cleaned on all three hosts before documentation CI. [Evidence](releases/preview-2.7.0-beta.3.md) records scope, failures, repair and cleanup. Stable/Dev publications are unchanged.

## Preview 2.7 beta.4 publication

[2.7.0-beta.4](https://github.com/Dash1971/maia-chess-android-preview/releases/tag/v2.7.0-beta.4) publishes #297 through release #298 after full exact-source CI, byte-identical independent Linux reproduction, established signing/reconstruction, ARM64/79M qualification, actual beta.3 signed upgrade and installed changed-feature checks. Public downloads were verified and all task-owned bulk was cleaned before this documentation pass. [Evidence](releases/preview-2.7.0-beta.4.md). Stable and Dev publications are unchanged.

## Preview beta.10 delivery

[Qualification and public verification](releases/preview-2.7.0-beta.10.md) are complete; task-owned build/test/signing output has been cleaned. [Stable 2.7.1 #129](https://github.com/Dash1971/maia-chess-android/pull/129) remains a draft pending phone testing and separate Stable qualification.
