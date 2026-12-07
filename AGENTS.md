# Mobile Maia development

- Follow Lichess's plumbing and complete handoffs, with Mobile Maia's own UI and approved capabilities. Reuse the normal game controller and widgets for play modes.
- Make small, bounded fixes. Prefer deleting unnecessary code and dependencies. Run the relevant existing app tests and analyzer.
- Use US English for app-owned English, documentation and GitHub prose; preserve other locales, identifiers, legal text and upstream quotations.
- Keep documentation limited to current use, building, contributing and releasing. Do not add audit, verification, status or preparation documents, historical decision logs, or mockups to the repository. Attach previews to the PR.
- Write release notes in GitHub Releases. Git history and closed issues retain past work.
- Preserve third-party licenses, attribution, source notices and model/training disclosures in THIRD_PARTY_NOTICES.md and bundled legal files.
- Develop app changes in Preview first; promote reviewed changes to Stable separately. Keep channel identities, versions and signing keys distinct. Follow docs/RELEASING.md for builds, publication and cleanup.
- Keep shared build/CI mechanics aligned at promotion; the owner explicitly schedules the #428/#433 cleanup for Stable's next promotion. Preserve Stable's USER_GUIDE.md, store metadata, changelogs and release gates.
- Reuse installed SDKs/caches and task-owned scratch. Preserve canonical Linux builds and independent Linux reproduction; Mac builds and ARM64 emulator checks are supported. Check expected growth plus a 10 GiB reserve; Mac builds need at least 25 GiB free. Use the checked build_workspace.py cleanup after retaining compact evidence outside the repository, and never clean another task's active work, signing keys or shared tools.
