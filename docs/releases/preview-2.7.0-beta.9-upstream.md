# Preview beta.9 dependency and upstream review

Reviewed December 5, 2026 (UTC), before freezing the release. No dependency or SDK upgrade is included. Fresh primary responses, archive hashes, exact lock queries and diffs are retained in compact release evidence. This review is distinct from CI and translation review.

- **Flutter/Dart:** retain Flutter 3.47.8 (`737ba8f885dc774b53b442759999a312c9461e4e`) / Dart 3.13.7. They contain the compromised-CA fix in [GHSA-frr6-h895-5pxp](https://github.com/dart-lang/sdk/security/advisories/GHSA-frr6-h895-5pxp). Current [Flutter stable changelog](https://github.com/flutter/flutter/blob/stable/CHANGELOG.md) lists 3.50.2; current [Dart stable changelog](https://github.com/dart-lang/sdk/blob/stable/CHANGELOG.md) lists 3.14.3. New renderer/toolchain/platform changes need separate qualification. The Flutter repository-credential logging correction is relevant to credential-bearing SDK URLs; this release uses the public credential-free Flutter origin. Dart workspace-migration and newer platform/compiler corrections do not require changing this qualified pin.
- **Gradle/Android/Kotlin:** retain Gradle 9.9.2, AGP 9.1.0 and Kotlin 2.4.20. Current [Gradle advisories](https://github.com/gradle/gradle/security/advisories) are patched by 9.9.2; reviewed critical catalog and high-severity daemon/TestKit/verification issues do not affect that pin. [Gradle 9.9.3](https://docs.gradle.org/9.9.3/release-notes.html), [AGP metadata](https://dl.google.com/dl/android/maven2/com/android/tools/build/gradle/maven-metadata.xml) and [Kotlin 2.5.0](https://github.com/JetBrains/kotlin/releases/tag/v2.5.0) are available. Defer that toolchain migration; preserve native/reproducible source pins. Existing API36/build-tools36.0.0 and pinned NDK remain; [platform-tools notes](https://developer.android.com/tools/releases/platform-tools) were reviewed without replacing shared installations.
- **ONNX/engines/models:** retain ONNX Runtime Android 1.24.3 and pinned Maia/Stockfish inputs. [ONNX servicing](https://onnxruntime.ai/docs/reference/releases-servicing.html) and [official Maven metadata](https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/maven-metadata.xml) supply current release information; GitHub ONNX release/advisory endpoints returned404, recorded as unavailable coverage, not an all-clear. Defer newer runtime servicing to a separate native/parity change. [Stockfish19/development releases](https://github.com/official-stockfish/Stockfish/releases) and [Maia3 source](https://github.com/CSSLab/maia3) were checked; no model/engine replacement is justified in this bug-fix publication.
- **Exact dependencies:** fresh OSV batch checked 98 exact hosted Pub/direct Maven queries, with no findings. This is not a complete Stable Maven security audit. [OSV API](https://google.github.io/osv.dev/api/) responses and actual queried versions are retained.
- **Chess APIs:** retain Chessground11.1.0 and dartchess0.15.0, current stable Pub releases. Preserve artwork filtering, source/notices and local framing/legality boundaries. Canonical source-bound chess review is rerun on the frozen source before builds/publication.

## Available Pub updates and decisions

Official version metadata and SHA-verified release-archive changelogs were inspected for every outdated package below. Defer these independently of app promotion: no advisory match requires an emergency update, while storage/FFI/plugin and SDK transitions require their own qualification. In particular, newer shared_preferences_android moves JNI/Pigeon and lazy legacy reads; package_info_plus changes KGP application; cupertino_icons and dynamic_color change platform/UI integration. Keep the reviewed lockfile for reproduction. Pure utility/testing corrections below are also deferred rather than mixing them into this release.

| Package | Locked | Available | Primary changelog |
| --- | --- | --- | --- |
| `clock` | 1.1.2 | 1.1.3 | [Official archive changelog](https://pub.dev/packages/clock/changelog) |
| `crypto` | 3.0.7 | 3.0.8 | [Official archive changelog](https://pub.dev/packages/crypto/changelog) |
| `cupertino_icons` | 1.0.9 | 2.0.0 | [Official archive changelog](https://pub.dev/packages/cupertino_icons/changelog) |
| `dynamic_color` | 1.9.0 | 2.1.0 | [Official archive changelog](https://pub.dev/packages/dynamic_color/changelog) |
| `fast_immutable_collections` | 12.0.1 | 12.0.2 | [Official archive changelog](https://pub.dev/packages/fast_immutable_collections/changelog) |
| `material_color_utilities` | 0.13.0 | 0.13.1 | [Official archive changelog](https://pub.dev/packages/material_color_utilities/changelog) |
| `meta` | 1.18.3 | 1.19.0 | [Official archive changelog](https://pub.dev/packages/meta/changelog) |
| `package_info_plus` | 10.2.1 | 10.2.2 | [Official archive changelog](https://pub.dev/packages/package_info_plus/changelog) |
| `platform` | 3.1.6 | 3.2.0 | [Official archive changelog](https://pub.dev/packages/platform/changelog) |
| `process` | 5.0.5 | 5.0.6 | [Official archive changelog](https://pub.dev/packages/process/changelog) |
| `shared_preferences` | 2.5.5 | 2.5.6 | [Official archive changelog](https://pub.dev/packages/shared_preferences/changelog) |
| `shared_preferences_android` | 2.4.27 | 2.5.5 | [Official archive changelog](https://pub.dev/packages/shared_preferences_android/changelog) |
| `shared_preferences_foundation` | 2.5.6 | 2.6.2 | [Official archive changelog](https://pub.dev/packages/shared_preferences_foundation/changelog) |
| `stack_trace` | 1.12.1 | 1.12.2 | [Official archive changelog](https://pub.dev/packages/stack_trace/changelog) |
| `sync_http` | 0.3.1 | 0.3.2 | [Official archive changelog](https://pub.dev/packages/sync_http/changelog) |
| `test_api` | 0.7.12 | 0.7.15 | [Official archive changelog](https://pub.dev/packages/test_api/changelog) |
| `vector_math` | 2.4.0 | 2.4.4 | [Official archive changelog](https://pub.dev/packages/vector_math/changelog) |
| `vm_service` | 15.3.0 | 15.4.0 | [Official archive changelog](https://pub.dev/packages/vm_service/changelog) |
| `web` | 1.1.1 | 1.1.2 | [Official archive changelog](https://pub.dev/packages/web/changelog) |
| `webdriver` | 3.1.0 | 3.2.0 | [Official archive changelog](https://pub.dev/packages/webdriver/changelog) |

## Lichess inventory sync

Resolved current Mobile main to `9fb391283c8ecea3588d1c9d83efebef20a84d5e` and freshly compared all 15 inventoried/support/reference files against the recorded baseline. Copied code, tests, focus/clock references and license are unchanged. Only online websocket constants and application/dependency pubspec changes differ outside the imported slices; Maia already uses multistockfish0.7.1. No code/pin update applies. This is inventory sync, not whole-app parity or Stable promotion. App-flow comparisons are recorded by the already reviewed #403 batch.
