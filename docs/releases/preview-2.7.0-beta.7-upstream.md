# Preview beta.7 upstream review — December 3, 2026

Fresh primary-source review for this release; no automatic dependency upgrades.

| Component | Decision |
| --- | --- |
| Flutter / Dart | Retain reproducible Flutter 3.47.8 / Dart 3.13.7. The compromised-CA advisory is fixed at these versions; earlier listed advisories are below these pins. Flutter 3.50 / Dart 3.14 is a separate SDK/plugin migration, deferred to preserve the qualified build boundary. |
| Gradle / AGP / Kotlin / Android tools | Retain Gradle 9.9.2 (includes the reviewed catalog/daemon/SFTP/snapshot/TestKit security fixes), AGP 9.1.0 and Kotlin 2.4.20 with the existing JDK/SDK/NDK. Gradle 9.9.3, newer AGP and newly released Kotlin 2.5.0 need separate compatibility/reproduction qualification; no relevant unfixed advisory was identified in the retained pins. Installed Android API36/build-tools36 remain. |
| ONNX / Stockfish / Maia | Keep ONNX Android 1.24.3, locked multistockfish 0.7.1/light 0.2.1, pinned network/model/classifier hashes. Newer ONNX 1.32.0 and Stockfish development builds are deferred: changing native/runtime/inference boundaries requires separate parity/performance/ABI qualification. Stockfish stable 19 is observed. Maia/model source was reviewed without changing accepted weights. ONNX GitHub release/advisory endpoints returned 404; official servicing and Maven metadata provide fallback coverage, not a complete vendor advisory clearance. |
| Chessground / dartchess | Merged upgrades 11.1.0 / 0.15.0 match current Pub stable and meet the pinned Lichess constraints. The source-bound checked review is run after candidate freeze and validated again before publication. |

## Other locked package updates

- `clock` 1.1.2 → 1.1.3: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/clock/changelog).
- `crypto` 3.0.7 → 3.0.8: Chunked HMAC sink fix/performance update reviewed; no HMAC chunked-sink call in app source. Preserve current checksum path and exact locks; separate update can be qualified. [Official changelog](https://pub.dev/packages/crypto/changelog).
- `cupertino_icons` 1.0.9 → 2.0.0: Deferred material_ui/cupertino_ui migration; preserve the current Flutter Material boundary. [Official changelog](https://pub.dev/packages/cupertino_icons/changelog).
- `dynamic_color` 1.9.0 → 2.1.0: Deferred material_ui/cupertino_ui migration; preserve the current Flutter Material boundary. [Official changelog](https://pub.dev/packages/dynamic_color/changelog).
- `fast_immutable_collections` 12.0.1 → 12.0.2: Top-level official changelog inspected separately (the archive also contains an example changelog); defer this patch until separate native-tree collection compatibility validation. [Official changelog](https://pub.dev/packages/fast_immutable_collections/changelog).
- `material_color_utilities` 0.13.0 → 0.13.1: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/material_color_utilities/changelog).
- `meta` 1.18.3 → 1.19.0: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/meta/changelog).
- `package_info_plus` 10.2.1 → 10.2.2: Deferred KGP/build registration change; current pinned build is qualified with AGP9.1 and existing plugin policy. [Official changelog](https://pub.dev/packages/package_info_plus/changelog).
- `platform` 3.1.6 → 3.2.0: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/platform/changelog).
- `process` 5.0.5 → 5.0.6: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/process/changelog).
- `shared_preferences` 2.5.5 → 2.5.6: Deferred platform/plugin storage changes during this game-state migration; require independent persistence and upgrade qualification. [Official changelog](https://pub.dev/packages/shared_preferences/changelog).
- `shared_preferences_android` 2.4.27 → 2.5.5: Deferred platform/plugin storage changes during this game-state migration; require independent persistence and upgrade qualification. [Official changelog](https://pub.dev/packages/shared_preferences_android/changelog).
- `shared_preferences_foundation` 2.5.6 → 2.6.2: Deferred platform/plugin storage changes during this game-state migration; require independent persistence and upgrade qualification. [Official changelog](https://pub.dev/packages/shared_preferences_foundation/changelog).
- `stack_trace` 1.12.1 → 1.12.2: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/stack_trace/changelog).
- `test_api` 0.7.12 → 0.7.15: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/test_api/changelog).
- `vector_math` 2.4.0 → 2.4.4: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/vector_math/changelog).
- `vm_service` 15.3.0 → 15.4.0: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/vm_service/changelog).
- `web` 1.1.1 → 1.1.2: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/web/changelog).
- `webdriver` 3.1.0 → 3.2.0: Reviewed official changelog; defer SDK/tool/test or nonessential patch change to a separate locked-dependency update, preserving this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/webdriver/changelog).

## Lichess offline-core sync

Resolved Mobile main to `4249baa8954f0c75cbcbc7909f6e9d8b647d3c0f`. All 13 inventoried production/test/license/controller/support files were freshly compared. Only pubspec changes: app version plus objective_c/web_socket dependencies outside the imported offline slices. Retain baseline source and documented local adaptations; no code/pin update applies. The independently resolved current dartchess parser is byte-identical to its recorded source; retain the temporary public-API framing adapter until upstream fixes are released. Actual hashes/diff are retained in compact release evidence. This is not a complete whole-app parity claim.

## Advisories, sources and counterpart

Exact final hosted Pub locks and direct ONNX/AGP/Kotlin Maven pins produced **97 OSV queries with zero findings**. This is bounded coverage, not a complete Maven/transitive/vendor audit. Dated API responses and advisory affected/patched ranges are retained.

- [Flutter releases](https://docs.flutter.dev/release/release-notes) and [SDK archive metadata](https://storage.googleapis.com/flutter_infra_release/flutter/releases/releases_macos.json).
- [Dart advisories](https://github.com/dart-lang/sdk/security/advisories) and [stable changelog](https://github.com/dart-lang/sdk/blob/stable/CHANGELOG.md).
- [Gradle advisories](https://github.com/gradle/gradle/security/advisories) and [9.9.3 notes](https://docs.gradle.org/9.9.3/release-notes.html).
- [Kotlin releases](https://github.com/JetBrains/kotlin/releases), [Android Gradle metadata](https://dl.google.com/dl/android/maven2/com/android/tools/build/gradle/maven-metadata.xml), [Android platform tools](https://developer.android.com/tools/releases/platform-tools).
- [ONNX servicing](https://onnxruntime.ai/docs/reference/releases-servicing.html), [official Maven metadata](https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/maven-metadata.xml).
- [Stockfish](https://github.com/official-stockfish/Stockfish/releases), [Maia3](https://github.com/CSSLab/maia3), [OSV](https://osv.dev).

Stable retains its own app/source inventory until 2.7 promotion. Existing shared release safeguards and source-bound dependency-review helper are compared against Stable; any differences are recorded separately. This release changes no shared build mechanics and authorizes no Stable/Dev publication.

Shared tooling counterpart: [Stable #106](https://github.com/Dash1971/maia-chess-android/pull/106) carries the source-bound chess review; it remains open and is not merged by this Preview publication. Existing source-tracking companion [Stable #103](https://github.com/Dash1971/maia-chess-android/pull/103) also remains open. Channel procedures retain their separate gates.

Upgrade-verifier precision companion: [Stable #120](https://github.com/Dash1971/maia-chess-android/pull/120) carries the identical `%clk` fractional-zero comparison and tests. Values, prose, other commands, NAGs and duplicate-path checks remain strict. Preview’s native legacy reader is not present in Stable 2.6, so the app-conversion fix applies only to Preview until promotion.

Release qualification also reproduced duplicates already embedded in an untouched legacy archive. The one-time reader now merges only complete matching subtrees with identical timing/evaluation metadata, unioning human annotations. Native records and new imports bypass that normalization. This adds a bounded, iterative legacy normalization helper; retirement remains tracked in Preview #77, rather than introducing another parser or persistence format. The archived fixture fails before the fix (five leaves including repeated lines) and passes afterward (three distinct leaves). Focused migration/Review regressions: 27 passed; analyzer clean. This app-only change has no Stable 2.6 counterpart because Stable has not adopted the native-tree migration.
