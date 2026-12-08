# Mobile Maia's filtered Chessground package

Upstream: https://github.com/lichess-org/flutter-chessground
Tag v11.1.0, commit 6acd24eeec642c146a26b414ecb9211008ddf6a2.

The lib/ renderer and included artwork are byte-identical to that commit. There
are no local renderer behavior patches. [THIRD_PARTY_NOTICES](../../THIRD_PARTY_NOTICES.md)
records the included artwork, authors, licenses and source references.

Local pubspec.yaml declares only the approved sixteen piece directories and
board textures. Examples, tests, Swift and development files are not vendored.
Complete artwork notices/license texts are bundled. Upstream enum values outside
Mobile Maia's PieceDesign allowlist have no corresponding bundled assets and
are not exposed by the app. Do not restore piece_sets wholesale or enumerate
all upstream PieceSet values when updating.

The app uses neutral background filters and retains its own analysis-arrow
overlays. Review source changes and rights before an update, preserve notices,
and keep the filtered package and app selectors aligned. From the app root, run
`flutter test test/board_styles_test.dart` and the relevant widget/input tests.
The [board/style suite](../../test/board_styles_test.dart) loads bundled assets
and resolution variants through Flutter's AssetManifest and checks the selectable
piece/board catalog. Follow the app's normal
[release verification](../../docs/RELEASING.md) for APK builds.
