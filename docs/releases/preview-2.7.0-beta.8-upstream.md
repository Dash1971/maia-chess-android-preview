# Preview beta.8 upstream review — December 4, 2026

Fresh primary-source and exact-lock review; no automatic dependency upgrades.

| Component | Review and decision |
| --- | --- |
| Flutter / Dart | Retain pinned Flutter 3.47.8 / Dart 3.13.7. The compromised-intermediate-CA advisory is patched at these versions; older listed advisories are below the pins. Current Dart 3.14.3 and the newer Flutter SDK line require a separate SDK/plugin/reproduction change; the current Dart patch concerns workspace migration, not this offline APK's runtime. |
| Gradle / AGP / Kotlin / Android tools | Retain Gradle 9.9.2, AGP 9.1.0, Kotlin 2.4.20, existing JDK17/SDK/NDK. Reviewed catalog-accessor, TestKit, dependency-verification, SFTP and daemon advisory ranges are fixed in the pinned Gradle. Gradle 9.9.3, newer AGP metadata and Kotlin 2.5.0 are separate compatibility/reproduction changes. API36/build-tools36 remain. |
| ONNX / Stockfish / Maia | Keep ONNX Android 1.24.3, locked multistockfish0.7.1/light0.2.1, pinned engine networks and 79M model/classifier hashes. New ONNX servicing releases and Stockfish development builds require independent native/inference parity and performance qualification. Maia main was freshly resolved; retain converted, pinned weights rather than automatically adopting GUI/UCI/source changes. |
| Chess renderer / rules | Chessground11.1.0 and dartchess0.15.0 remain current against Pub and the inspected Lichess constraint. Preserve approved artwork filtering and the local documented adaptations. The build wrapper also performs the exact-source review and publication freshness check. |

## Locked Pub updates

Official version metadata and verified package archives/changelogs were freshly inspected. These upgrades are deferred to separate dependency changes, with reasons below; none is silently applied during publication.

- `clock` 1.1.2 → 1.1.3: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/clock/changelog).
- `crypto` 3.0.7 → 3.0.8: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/crypto/changelog).
- `cupertino_icons` 1.0.9 → 2.0.0: Major UI/assets or platform behavior changes need a separate visual/plugin audit. [Official changelog](https://pub.dev/packages/cupertino_icons/changelog).
- `dynamic_color` 1.9.0 → 2.1.0: Major UI/assets or platform behavior changes need a separate visual/plugin audit. [Official changelog](https://pub.dev/packages/dynamic_color/changelog).
- `fast_immutable_collections` 12.0.1 → 12.0.2: Tree/path dependency behavior changes need a separate native-tree and round-trip review. [Official changelog](https://pub.dev/packages/fast_immutable_collections/changelog).
- `material_color_utilities` 0.13.0 → 0.13.1: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/material_color_utilities/changelog).
- `meta` 1.18.3 → 1.19.0: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/meta/changelog).
- `package_info_plus` 10.2.1 → 10.2.2: Build/plugin registration changes need separate Android toolchain and reproducibility qualification. [Official changelog](https://pub.dev/packages/package_info_plus/changelog).
- `platform` 3.1.6 → 3.2.0: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/platform/changelog).
- `process` 5.0.5 → 5.0.6: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/process/changelog).
- `shared_preferences` 2.5.5 → 2.5.6: Storage/plugin changes need independent persistence and signed-upgrade qualification; retain the reviewed lock during save-recovery fixes. [Official changelog](https://pub.dev/packages/shared_preferences/changelog).
- `shared_preferences_android` 2.4.27 → 2.5.5: Storage/plugin changes need independent persistence and signed-upgrade qualification; retain the reviewed lock during save-recovery fixes. [Official changelog](https://pub.dev/packages/shared_preferences_android/changelog).
- `shared_preferences_foundation` 2.5.6 → 2.6.2: Storage/plugin changes need independent persistence and signed-upgrade qualification; retain the reviewed lock during save-recovery fixes. [Official changelog](https://pub.dev/packages/shared_preferences_foundation/changelog).
- `stack_trace` 1.12.1 → 1.12.2: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/stack_trace/changelog).
- `sync_http` 0.3.1 → 0.3.2: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/sync_http/changelog).
- `test_api` 0.7.12 → 0.7.15: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/test_api/changelog).
- `vector_math` 2.4.0 → 2.4.4: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/vector_math/changelog).
- `vm_service` 15.3.0 → 15.4.0: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/vm_service/changelog).
- `web` 1.1.1 → 1.1.2: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/web/changelog).
- `webdriver` 3.1.0 → 3.2.0: SDK/tool/test or nonessential maintenance change; preserve this release’s reproducible SDK and app boundary. [Official changelog](https://pub.dev/packages/webdriver/changelog).

## Lichess offline-core sync

Resolved current Mobile main to `4249baa8954f0c75cbcbc7909f6e9d8b647d3c0f` and freshly compared all 15 inventoried/support/reference files against their recorded source. Imported code, clock/controller references, adapted test references and license are unchanged. Only online websocket defaults/documentation and upstream application/dependency pubspec entries differ from the original baseline; they do not change the imported offline slices. Retain the documented local adaptations and pins. The current dartchess parser was also resolved and hashed independently; the compact receipt records its comparison. This is not a whole-app parity or Stable-promotion claim.

## Advisory coverage and sources

Exact hosted Pub locks and direct ONNX/AGP/Kotlin Maven pins produced **97 OSV queries with zero findings**. This is bounded coverage, not a complete transitive Maven/vendor audit. ONNX GitHub release/advisory endpoints returned404; official servicing documentation and Maven metadata were retained instead, without treating an unavailable advisory feed as clear.

- [Dart advisories](https://github.com/dart-lang/sdk/security/advisories), [Dart stable changelog](https://github.com/dart-lang/sdk/blob/stable/CHANGELOG.md), and [Flutter releases](https://docs.flutter.dev/release/release-notes).
- [Gradle advisories](https://github.com/gradle/gradle/security/advisories), [Gradle9.9.3 notes](https://docs.gradle.org/9.9.3/release-notes.html), [AGP metadata](https://dl.google.com/dl/android/maven2/com/android/tools/build/gradle/maven-metadata.xml), and [Kotlin releases](https://github.com/JetBrains/kotlin/releases).
- [ONNX servicing](https://onnxruntime.ai/docs/reference/releases-servicing.html), [ONNX Maven metadata](https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/maven-metadata.xml), [Stockfish](https://github.com/official-stockfish/Stockfish/releases), [Maia3](https://github.com/CSSLab/maia3), and [OSV](https://osv.dev).

## Counterpart

The merged app, localization and app-test changes stay in Preview until planned promotion, following the December4 owner instruction. The native-test harness only adds the Preview-specific PGN decoder and its owning test to its existing compile list; Stable has not adopted that decoder, so no current Stable port applies. Shared release mechanics are compared separately. Existing tooling companions [Stable106](https://github.com/Dash1971/maia-chess-android/pull/106) and [Stable120](https://github.com/Dash1971/maia-chess-android/pull/120) remain open; this release neither duplicates app work nor publishes Stable/Dev.

Native qualification found a stale fixture assumption after the reviewed PGN navigation change: import now retains a parent and pushes a child Analysis route. The Android fixture now selects the ReviewPage belonging to the current ModalRoute, retaining its imported-mate, move and real-engine assertions and existing timeouts. The focused native case passes. No app code changes; this Preview-only app-test repair has no current Stable counterpart before promotion. Canonical/independent qualification repeats on the refrozen commit; the first candidate was not published.
