# Home layout — Preview 2.7 follow-up

Implemented in draft [PR #300](https://github.com/Dash1971/maia-chess-android-preview/pull/300).
Not included in beta.4 or PR #297. These app-source changes need a later build.

- The play card contains side, rating, time control and Start game.
- Analysis Board and Recent games are full-width actions outside the play card.
- Endgame drills and Scan board share a smaller row, stacking for narrow layouts
  or large text. Labels wrap and use existing ten-language translations.
- Settings and Bluetooth are 56 dp icon buttons with accessible tooltips.
  Connected boards use the accent color and a connected dot.
- Landscape retains two columns. Start stays at the bottom of the play card
  when its controls fit. Right-side shortcuts scroll above the fixed footer.
- Bluetooth opens the existing board controls in a scrollable bottom sheet:
  connection, discovery/selection, readiness, battery, sound and required motor
  setup confirmation. Existing connection and protocol handlers are reused.

Drill entry, scanner entry, Recent games, settings and game launch use their
existing handlers. Gameplay, custom time controls and storage safeguards remain.

Stable 2.6 has no drills/scanner shortcuts to port. This Preview feature reaches
Stable through separate 2.7 promotion; shared build tooling is unchanged.

## Actual Flutter renders

Host-only widget renders from this PR; not Android APK screenshots.

![Portrait Home](images/home-layout-27/home-390-844.png)

![Landscape Home](images/home-layout-27/home-844-390.png)

![Tablet Home](images/home-layout-27/home-1024-768.png)
