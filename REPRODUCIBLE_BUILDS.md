# Reproducible Android builds

Mobile Maia Preview's Android release build is reproducible when the same source
revision, Flutter SDK, Java runtime, Android SDK, host operating-system family,
and locked Dart dependencies are used.

## Current source pins

Use the pins in the **checked-out commit**, including when reproducing an older
release. Current main selects Flutter 3.47.8 / Dart 3.13.7 and Gradle 9.9.4. The wrapper and offline guard pin the official checksum for the
December 10 fixes: [Kotlin DSL plugin accessors](https://github.com/gradle/gradle/security/advisories/GHSA-586q-8676-p43g)
and [repository filters](https://github.com/gradle/gradle/security/advisories/GHSA-882j-w269-vr32).
The authoritative files are [`.fvmrc`](.fvmrc), the
[Gradle wrapper](android/gradle/wrapper/gradle-wrapper.properties), and their
reviewed guards in `tool/prepare_reproducible_flutter_sdk.py` and
`tool/verify_gradle_wrapper.py`. JDK 17, Android SDK 36 and the pinned Flutter
NDK remain required.

Do not change an old release tag or substitute today's SDK when reproducing that tag.

## Build mechanics

Build with:

```sh
FLUTTER_BIN=/path/to/flutter tool/build_android_release.sh
```

Official releases additionally provide the three signing environment
variables documented by `android/app/build.gradle.kts`. When those variables
are absent, the same command produces the unsigned APK required for independent
verification.

Release builds intentionally do not use Dart obfuscation. Obfuscation provides
no useful source secrecy for this AGPL-licensed application, makes crash traces
less useful, and uses randomized symbol mappings that prevent independent
builds from matching.

The pinned Flutter SDK still does not forward its filesystem-root settings through the
Android Gradle task. The release script therefore adds the generated Dart
plugin registrant to the generated package configuration under the stable URI
`package:mobile_maia_generated/dart_plugin_registrant.dart`. This prevents an
absolute checkout path from being embedded in `libapp.so` and allows builds
made from different directories to match. The tracked dependency lockfile is
unchanged; only the generated `.dart_tool/package_config.json` is adjusted.
Flutter's release configuration pass runs first so test-only native plugins
are still excluded from the generated Android registrant.

The Android build disables linker build IDs for the three bundled Stockfish
libraries because the NDK otherwise gives byte-identical native code different
20-byte IDs. The release commit timestamp is also passed into their CMake task
inputs, preventing a stale native cache from retaining an older `__DATE__`
value.

Preview's JNI plugin also disables the Android linker build ID. Otherwise its
stripped `libdartjni.so` files retain build IDs that differ across build paths,
even when every other byte is identical. This preserves the existing 16 KB
alignment and native code. Stable's current lockfile has no JNI plugin, so this
Preview-specific project configuration has no current Stable counterpart; carry
it with the plugin stack during the planned app promotion.

`tool/verify_native_build_ids.py` rejects GNU build IDs in the rebuilt JNI and
Stockfish libraries for every packaged ABI. Both the release wrapper and APK
verification run this guard, so a regression fails on the first build rather
than waiting for a second-host comparison. Prebuilt Flutter/ONNX libraries keep
their upstream IDs. Disabling these IDs costs automatic debug-symbol lookup for
the affected libraries; it does not change app signing or execution.

F-Droid's recipe builds the checked-out project's Gradle configuration, so it
inherits these linker options. Carry the JNI configuration with that dependency
when promoting to Stable. Do not strip IDs only in F-Droid YAML: the developer
APK and F-Droid rebuild must apply the same configuration before signing. Never
rewrite a published tag or its historical recipe to apply this policy retroactively.

The pinned `multistockfish_light` package downloads the Stockfish 19 Light NNUE
network during CMake configuration. Before every release build, Mobile Maia
applies a narrowly guarded patch to that exact package version and source line.
CMake must verify SHA-256
`61e7af4bb97d51eeeb25d322916f86513b5cd3a827ce189c98c6e31946f99e5b`
and fail the build if the download is incomplete or different. This prevents a
partial network response from being embedded into only one ABI's native
library.

Android NDK packages with the same revision contain host-specific compiler
builds. In particular, NDK 28.2.13676358 produces different native output on
macOS and Linux. Starting with Preview version 2.1.0-beta.21, the canonical
unsigned release APK is therefore built on Linux by the manually dispatched
GitHub Actions Android job. A separate Linux host must rebuild the same source
commit and produce the same APK SHA-256 before signing. The developer signing
key remains offline: the verified Linux artifact is downloaded and signed
without rebuilding it.

The pinned Flutter SDK still discovers resolution-aware asset directories with an unsorted
filesystem listing. That can serialize identical image variants in a different
order in `AssetManifest.bin`. The release script applies a narrowly guarded
backport to the pinned Flutter checkout before building: it sorts the discovered
variant paths, invalidates any previously compiled Flutter tool snapshot, and
refuses any unexpected Flutter revision or source shape.

## Verification

Follow [build storage and cleanup](docs/RELEASING.md#workspace-and-cleanup) on every build,
signing and test host. The build wrappers run a disk preflight on Mac and Linux.
Keep artifacts until the published download is verified, then clean task-owned
intermediates and bulk output while
retaining compact evidence. Cleanup is required before release-task completion.

For Preview version `2.1.0-beta.21` and later, the GitHub Actions build and a
clean independent Linux build from the same revision must have identical
SHA-256 hashes. The workflow requires the expected full source SHA, refuses a
checkout mismatch, and retains the APK hash plus source, runner, Flutter, Java,
NDK, and Clang provenance. To verify a developer-signed APK, use
[`apksigcopier`](https://github.com/obfusk/apksigcopier) to extract its
signature, apply that signature to the independently built unsigned APK, and
compare the reconstructed APK byte-for-byte with the published APK.

<a id="gradle-security-pin"></a>

## Pinned tools and F-Droid

The checked-out .fvmrc, wrapper and preparation helpers select the required
Flutter/Gradle revisions and official checksums. Update pins only with compatible
build verification. The canonical F-Droid recipe uses the repository's wrapper,
model check and reproducibility preparations; check its actual recipe when
changing those interfaces. Preserve old release tags for reproduction.
