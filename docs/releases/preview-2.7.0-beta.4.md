# Preview 2.7.0-beta.4

Candidate: **2.7.0-beta.4+2704**, December 1, 2026. Publication pending.

Drill setup and completed-game controls are clearer and safer to use.

- Show the selected goal and technique just below the drill picker, with one Maia rating label and a shorter clock caption. Start and Resume stay below the scrollable controls; very short screens can scroll the whole form.
- Use an **Include pawns** switch for the seven original mating drills, preserving existing saved choices. The two with-pieces collections always retain your own pawns.
- **Reset defaults** now resets drill setup choices while preserving saved games, sampling data and the resumable attempt’s original position, moves and clocks.
- Setup’s Home icon returns Home; Android Back retraces one route. Existing checkpoint protection remains.
- Results appear immediately. Retry, New position, Analysis Board, Save game and Drill menu become available after 1.5 seconds to prevent accidental taps. Outside taps and Android Back dismiss the popup immediately and leave the finished position visible.

All play uses the existing game screen and handlers. Earlier Preview features carry forward; Stable and Dev releases are unchanged.

Install the gold-icon Preview alongside Stable: download the APK below, or add `https://github.com/Dash1971/maia-chess-android-preview` to Obtainium and enable prereleases. Preview uses separate data; export PGNs to move games between channels.

Exact-source qualification and public-download verification accompany `verification.zip` and `SHA256SUMS.txt`.

## Qualification

Source review found no blocking defect at PR #297 head5e3333c. Static analysis,205 focused drill/reset/result checks and77 localization checks pass. One initial invocation named a nonexistent localization test; that load error is retained and the four actual suites passed. Full exact-source CI, independent Linux reproduction, signing, ARM64/79M native checks, actual signed beta.3 upgrade and installed changed-feature checks remain required.

No shared build/CI/helper change requires a companion: Stable has no drill setup or result screen and receives this feature only through separate2.7 promotion.

See the [dated upstream review](preview-2.7.0-beta.4-upstream.md).
