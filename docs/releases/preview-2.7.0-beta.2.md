# Preview 2.7.0-beta.2

Release candidate source; publication and qualification evidence will be recorded here after all gates pass. Stable and Dev releases are unchanged.

- Endgame drills now use the regular game screen, with the same board interaction, premoves, move history, player rows, clocks, menus, automatic resume, wake lock and Analysis preferences.
- Fix human move timing in regular games and drills, including custom controls: select pacing from initial seconds + 40 × increment. Distributions themselves are unchanged. Drills use Maia’s initial allowance, including its 30-second bonus.
- Fix explicit drill Save game retry after checkpoint/archive failures, protect unsaved moves when leaving setup, and respect Cancel when leaving Analysis.
- Preserve beta.1 drill checkpoints, normal active games and separate drill recovery; drills enter Recent games only through explicit Save game.
- Fix terminal premoves so no move is applied after Maia ends the game.

Open Board Scanner, Open Brilly Finder and electronic-board support carry forward from beta.1. Scanner F-Droid acceptance remains unresolved before Stable promotion; the maintainer’s Preview publication authorization remains applicable.

Install the gold-icon Preview alongside Stable. Direct APK and Obtainium source: https://github.com/Dash1971/maia-chess-android-preview/releases (enable prereleases in Obtainium). App data remains separate from Stable.

[Fresh upstream review and deferrals](../dependency-audit-2026-11-30-preview27-beta2.md) precedes exact-source qualification.
