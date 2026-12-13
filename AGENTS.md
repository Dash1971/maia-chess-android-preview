# Mobile Maia Preview release repository

Source, issues, app PRs and current documentation live in
[the canonical repository](https://github.com/Dash1971/maia-chess-android).
Feature PRs target its `preview` branch. Stable `main` receives tested Preview
changes only after explicit promotion approval. This repository retains Preview
build releases and historical source/discussions; do not develop a second app
patch here. See [migration #139](https://github.com/Dash1971/maia-chess-android/issues/139)
for branch/build/publication status. Preserve existing tags, artifacts, channel
identities, signing keys, update feeds and release qualification.

The rules below continue to apply to retained source and release work.

- Follow Lichess's plumbing and complete handoffs with Mobile Maia's own UI; reuse the normal game controller and widgets for play modes.
- Look at the Lichess implementation first; any difference needs an explicit owner decision, and an existing difference in code is not approval.
- Read docs/LICHESS_DIFFERENCES.md before porting from Lichess or replacing local code.
- Ask the owner before choosing a data migration, dropping old saves or a reset; do not keep a different design solely to preserve old saves.
- Make small, bounded fixes, prefer deleting unnecessary code/dependencies, and run the relevant existing tests and analyzer.
- Use Lichess app/website wording in context for every supported language and US spelling for app-owned English; preserve identifiers, legal text and upstream quotations.
- Where Lichess has no equivalent, use official localized Google/Android wording for platform settings and official AI documentation for terms such as Temperature and Top-P.
- Never reuse a language-setting message for a theme setting just because their English labels match.
- Publish research reports, datasets and tools in mobile-maia-research; keep only a short summary and link in the app repository.
- Before every Preview release, check upstream security advisories and dependency updates without being asked; a passing lockfile check does not perform that review.
- Use the light Dev release process in docs/RELEASING.md.
- A build, CI or release-tooling change needs a linked matching PR in the other repository or a recorded reason for the difference; do not wait for promotion.
- Develop app changes on the canonical repository's `preview` branch, then promote tested changes to Stable `main` only after owner approval; preserve channel identities, versions and signing keys.
- A Preview or Dev release never authorizes a Stable or app-store release.
- Keep docs current, tight and useful to newcomers in README → topic doc → ARCHITECTURE order; update affected docs in the same PR as each change and keep release/audit/status history out of source.
- Attach mockups and screenshots to the PR rather than adding work previews to the repository.
- Put release notes in GitHub Releases; Git history and closed issues retain past work.
- Preserve third-party licenses, attribution and disclosures in THIRD_PARTY_NOTICES.md and bundled legal files.
