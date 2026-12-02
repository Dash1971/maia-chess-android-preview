# Preserved saved-game recovery — export prototype

Private source prototype for PR #337 review. This is not published and does not
claim owner approval for a release. It provides the bounded recovery access
needed before a failed legacy conversion can release the active slot.

Settings shows **Export recovery files** only when preserved files exist.
The action opens the existing Android document picker with a ZIP destination.
The existing PgnDocuments picker/result/IO executor streams the fixed private
`sessions/recovery` directory through a 25-line pure Kotlin helper. No caller
can provide a source path. Export reads opaque bytes without parsing saves.
Canceling or successfully exporting never deletes originals. There is no
new screen, automatic sharing, runtime decoder or archive-management framework.
Diagnostics never include raw saved-game/PGN content.

The two app-specific messages are localized in all ten catalogs and generated
by Flutter's official localization tool. This is an editorial translation,
not native-speaker certification. Existing terminology/source contracts pass.

Measured against f21eef4: 38 app-owned Dart lines and 32 app-owned Kotlin lines
are added (70 maintained runtime lines), plus 82 generated localization lines.
These are export-access costs alone. Copy verification/tombstone handling and
the existing one-time legacy converter are separate maintained costs and must
be disclosed together before accepting the complete recovery change.

Two widget tests verify discoverability and explicit/canceled export. The pure
native ZIP test covers exact invalid-UTF8 bytes, all generations/manifest,
repeat export with unchanged originals, missing sources and outside-link
rejection. The existing native host harness includes this source/test; no APK
build is required by this task. Exact results are reported separately.

This is a Preview 2.7 app recovery feature. Stable 2.6 lacks the native tree and
D50 converter, so there is no standalone Stable tooling port. Carry the same
export/test helper with the coherent 2.7 app promotion and qualify both channels
separately; no release or app promotion is authorized by this prototype.
