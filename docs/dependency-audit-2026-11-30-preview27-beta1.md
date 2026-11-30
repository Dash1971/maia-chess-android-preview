# Preview 2.7 beta.1 upstream review — 30 November 2026

> Later licensing decision: [accepted for Stable 2.7](decisions/2026-11-30-board-scanner-stable.md). This supersedes the pending scanner licensing condition recorded below.

Fresh review completed across the November 29 UTC / November 30 JST boundary.
The exact final lockfile has 63 hosted-Pub/direct ONNX, AGP and Kotlin OSV queries
with no findings. This is scoped Preview coverage, not a complete Stable
transitive-Maven audit. Publisher release/advisory responses and hash-verified
update archives are retained with compact release evidence.

## Targeted engine correction

Adopt multistockfish/chess/light/variant **0.7.1 / 0.7.1 / 0.2.1 / 0.5.1**.
The [upstream changelog](https://pub.dev/packages/multistockfish/changelog)
describes an output-buffer race that can duplicate or splice UCI replies,
including bestmove. Comparison with the locked 0.1.0 native source confirms its
unsynchronized output implementation is affected. The app already uses the
supported create/dispose interface. The engine remains Stockfish 19 Light with
the same embedded NNUE; no analysis settings or grading cutoff change.

Update the exact-version build guard to 0.2.1. Its required CMake source block,
NNUE SHA-256 and fail-closed download behavior are unchanged. The guard and tests
match [Stable companion #97](https://github.com/Dash1971/maia-chess-android/pull/97),
a separate draft based on reset-fixture #96. Neither Stable publication nor
merging that companion is authorized by this Preview release.

## Other upgrade decisions

Reviewed 23 available Pub update archives: adopt the four engine updates and
defer 19 with individual reasons in the evidence. Keep dartchess's current PGN
command/annotation semantics, the existing Android preferences implementation,
the pinned Flutter test graph and tested theme/plugin behavior. Newer PGN APIs,
Pigeon/jni storage implementations and UI/tooling migrations require separate
compatibility work. No applicable advisory was found in the reviewed scope.

Retain shared Flutter 3.47.8 / Dart 3.13.7 with the guarded reproducibility
preparation and reviewed TLS security fix. Newer stable compiler changelogs were
reviewed; no compiler migration is required for this candidate. Retain
AGP 9.1.0 and Kotlin 2.4.20. [Gradle 9.9.2](https://docs.gradle.org/9.9.2/release-notes.html)
already fixes the reviewed advisory ranges; [9.9.3](https://docs.gradle.org/9.9.3/release-notes.html)
adds a Windows ImDisk user-home startup fix, which does not affect these Linux
and Mac builders.

## ONNX and model limits

Keep CPU ONNX Runtime 1.24.3 with trusted, pinned Maia/scanner graphs. GitHub
ONNX release and advisory API endpoints returned 404. This is unavailable
coverage, not an empty advisory feed. Fresh [official servicing guidance](https://onnxruntime.ai/docs/reference/releases-servicing.html),
[Android Maven metadata](https://repo.maven.apache.org/maven2/com/microsoft/onnxruntime/onnxruntime-android/maven-metadata.xml)
and exact-version OSV results were reviewed. No external model loading or GPU
plugin is enabled.

Maia's 79M identity is unchanged. New scanner and classifier assets have exact
pins, public source references and retained AGPL notices. Scanner training-data
and F-Droid acceptance questions remain disclosed. Maintainer direction is
required and recorded separately before Preview publication; this review does
not claim F-Droid approval or resolve that policy question.

Primary sources also include [Dart advisories](https://github.com/dart-lang/sdk/security/advisories),
[Flutter changelog](https://github.com/flutter/flutter/blob/stable/CHANGELOG.md),
[Gradle advisories](https://github.com/gradle/gradle/security/advisories),
[Kotlin releases](https://github.com/JetBrains/kotlin/releases),
[Android tools](https://developer.android.com/tools/releases/platform-tools),
[Stockfish releases](https://github.com/official-stockfish/Stockfish/releases) and
[Maia sources](https://github.com/CSSLab/maia3).
