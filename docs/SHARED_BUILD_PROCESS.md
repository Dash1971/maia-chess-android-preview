# Shared Stable and Preview build process

Build, CI, verification and cleanup improvements must be assessed in both
repositories in the same task. This is not authorization to promote app features
or publish another channel.

## Ownership

| Documentation | Authority | Other repository |
| --- | --- | --- |
| Stable releases and distribution status | Stable `docs/RELEASING.md`, Stable release pages and their distribution evidence | Link to Stable; do not claim that Preview publication updates Stable, F-Droid or Zapstore. |
| Preview/Dev releases and planned work | Preview `docs/RELEASING.md`, release pages and roadmap | Link to Preview; keep published Stable behavior distinct. |
| Build storage, operator setup and counterpart rules | Shared files below, maintained together | Keep complete synchronized local copies so a checked-out release remains usable. |
| Feature behavior | Stable owns released behavior; Preview owns upcoming changes | Keep equivalent local copies synchronized at promotion; document channel/version differences explicitly. |
| Historical qualification, proposals and decisions | The dated source record | Link to its immutable source or retained record; do not rewrite it as current acceptance. |

## Counterpart review

1. Inspect the counterpart's current branch before changing shared mechanics.
2. Port applicable changes in a linked companion PR, keeping shared helpers
   identical. Run relevant checks in both repositories.
3. Record each companion and a concrete reason for any intentional difference.
   A pending app promotion does not replace a tooling port that already applies.
4. Report each PR's CI and merge status separately. Preserve channel-specific
   source, signing, model and publication requirements.

For the owner-requested cleanup in [Preview #428](https://github.com/Dash1971/maia-chess-android-preview/issues/428),
Stable receives the same cleanup at its next planned promotion. Its current
release procedure remains authoritative until then. This is an explicit exception
to the usual immediate tooling companion rule. Stable main `cdd92e49` was
inspected; its F-Droid recipe calls only the retained reproducibility/model
helpers. No Stable app changes or publication are included.

The retained shared build helpers are `build_workspace.py`, the three
`prepare_reproducible_*` helpers, `verify_gradle_wrapper.py`, `verify_model.py`,
`verify_release_apk.py` and its payload/license helpers, plus `run_ci_gradle.py`.
Keep their applicable mechanics aligned at promotion while preserving channel
identities and release gates.

## Lichess source tracking

Follow the [offline-core provenance inventory](../lib/src/lichess/UPSTREAM.md)
when copying, porting or syncing Lichess code. Review upstream changes alongside
the channel's dependency audit and retain dated taken/declined decisions. Port
applicable shared fixes with linked companion PRs; document inventory differences
while feature promotions are pending. This does not change channel release gates.

## Documentation paths and promotion sync

Before freezing a promotion, compare every affected feature page with its
counterpart. Synchronize current behavior, storage/recovery contracts, architecture,
credits and limits in both repositories. Retain separate channel identities,
Dev-only behavior and artifact-specific qualification. After publication, update
release-status wording and link the actual release evidence in both copies.

Stable groups localization docs and older verification records in subfolders and
names its continuation guide `ELECTRONIC_BOARD_CONTINUATION.md`. Preview keeps
its existing paths. These layout differences are intentional; retain forwarding
stubs and public anchors, and adjust links when copying shared content.

Repository homepage/topics were deferred outside the earlier cleanup scope,
not rejected as a project policy. They remain optional and unchanged.

Stable retains its dependency/security, canonical F-Droid and Zapstore gates.
Preview retains full exact-source qualification; Dev retains its lighter
procedure and separate identity. For the 2.6 board policy, Chessnut and Grand
Kingdom are supported while Pegasus is withdrawn; this does not retroactively
change older published APKs. Automatic diagnostics remain Dev-only. Preserve
channel identities and fail-closed packaging checks when synchronizing tooling.

## CI dependency rate limits

Gradle-resolving CI jobs restore the existing pinned setup-java action’s Gradle cache, keyed by Android build scripts/wrapper and the Pub lockfile. Cache reuse does not change dependency versions, source guards or independent reproduction. The shared `tool/run_ci_gradle.py` retries only a failed Gradle dependency-resolution section containing HTTP429, at most three identical commands with30/60-second delays. Successful commands and compile/source/security failures are not retried. Per-attempt logs and exit status remain release/audit evidence. No mirror, lock refresh, signing change or app promotion is added. The cold-cache first run still depends on upstream availability.

## Continuous integration

Every push and pull request runs the same localization generation, analyzer and
Flutter tests. There is no documentation classifier or aggregate gate job.
The optional manual Android job remains the canonical Linux build path.
