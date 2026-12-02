# Lichess clock display in Preview 2.7

Implemented in draft source for [#323](https://github.com/Dash1971/maia-chess-android-preview/issues/323),
not yet merged or published. Stable promotion remains part of the 2.7 work.

The existing player rows use the stateless Lichess clock display. Light/dark
colors come from the app theme. Low-time background begins at 12.5% of the
side's initial time, rounded down to seconds and clamped to 10–60 seconds.
Each drill side uses its own allowance, including Maia's extra 30 seconds.

Game Settings adds **Tenths of seconds**: Never, When time remaining < 10 seconds
(default), or Always (below one hour). The choice persists independently of game
data; Settings reset restores the default. Existing records need no conversion.
Like upstream, paused subsecond clocks show hundredths when fractions are enabled,
and the display uses a period for fractional seconds in every locale. The setting
labels follow the pinned Lichess catalogs in all ten languages.
The decimal separator changes from the old locale-aware separator to Lichess's
period in every language. Display refresh follows upstream at 100 ms so tenths
do not skip alternate digits; elapsed time still comes from the existing watch.
Only the running side is styled as active. Background pauses and a drill's
first-move inspection keep both clocks inactive, even when their readings do not
change during the transition.

The board, player-row layout and clock sizing remain familiar. This port adds
no timer/controller: the existing shared game loop still owns elapsed time,
increments, premove penalties, pause/background behavior, history and restore.
Unknown historical clock values remain an em dash rather than an invented zero.

Exact source hashes, scoped Material/style adaptations and the upstream Never
fractional-display correction are in the [source inventory](../lib/src/lichess/UPSTREAM.md).
The [third-party notice](../THIRD_PARTY_NOTICES.md#lichess-clock-display) retains
attribution; GPL text is bundled. Current source checks cover theme/threshold
boundaries, tenths/reset, narrow large-text layout, locale changes, drill budgets,
history/takebacks and saved clock metadata. Installed Android qualification on
the final integrated source remains required before release.
