# Contributing

Report bugs and discuss changes in
[canonical issues](https://github.com/Dash1971/maia-chess-android/issues).
Feature PRs target the canonical repository's
[`preview` branch](https://github.com/Dash1971/maia-chess-android/tree/preview);
Stable `main` receives tested Preview code only after promotion approval.
This repository now hosts Preview build releases and historical source and
reviews, rather than new app development. See the
[migration tracker](https://github.com/Dash1971/maia-chess-android/issues/139).
Use [private reporting](SECURITY.md) for security vulnerabilities. Read the
[working rules](AGENTS.md) and [architecture](docs/ARCHITECTURE.md).

## Setup and checks

Use the [canonical contributor guide](https://github.com/Dash1971/maia-chess-android/blob/preview/CONTRIBUTING.md)
for current development. The setup/check instructions below remain for retained
source and historical release reproduction; always use the exact release tag's
instructions when verifying an old APK.


Follow the [README build setup](README.md#build). Reuse installed Flutter/JDK/
Android tools and caches; model downloads need the
[workspace preflight](docs/RELEASING.md#workspace-and-cleanup).
A source ZIP contains model pointers rather than weights.

```sh
flutter pub get --enforce-lockfile
python3 tool/check_localization.py
flutter gen-l10n
git diff --exit-code -- lib/l10n pubspec.lock
flutter analyze
flutter test --reporter expanded
```

Every push and PR runs these app checks. Check upstream manually when updating
a dependency; builds do not require a dependency-deferral receipt.

Edit all relevant ARB catalogs, preserve IDs/ICU placeholders and use generated
l10n accessors. Use Lichess's app/website translations in context and request
native-language review for changed wording. The checker retains untranslated-
English exceptions, embedded-temperature and canonical license/product checks.
Commit generated localization Dart with its ARBs.

Keep fixes small and explain the problem, resulting behavior and relevant
validation in the PR. Format changed Dart and test affected layouts, including
large text. Attach mockups/screenshots to the PR; keep historical work records
out of source. Release notes belong in GitHub Releases.

App changes are developed on the canonical repository's `preview` branch before
a tested, explicitly approved promotion to Stable `main`. Preserve
Stable's user guide, store metadata and changelogs. Build/publication follows
[Releasing](docs/RELEASING.md); a debug run does not qualify an APK.
