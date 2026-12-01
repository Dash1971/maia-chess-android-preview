# Drill settings reset and result controls

Draft Preview follow-up to beta.3, December 1, 2026. Not yet published.

## Reset defaults

Settings resets the drill setup preference record, including the last selected
drill, independent drill rating, pawn preference, per-drill time and increment.
It leaves games, sampling data and the separate resumable drill checkpoint intact.
Opening setup then uses the current 10-second / 30-second / one-minute defaults.
Resume uses the saved attempt's original position, moves and clocks. Home's
ordinary play rating remains unchanged, and provides the fresh drill rating.
Canceling the reset changes neither preferences nor recovery data. A failed
preference write uses the existing reset error and retry path.

## Drill menu navigation

The setup screen uses the ordinary outlined **Home** icon at top left, replacing
the Back arrow. It returns to Home using the existing checkpoint protection.
Android Back still retraces one route. Both preserve an unfinished drill for
Resume; an actual checkpoint write failure still uses the existing recovery path.

## Result controls

The result appears immediately in the existing modal dialog style, with a small
trophy for success or neutral flag otherwise. The summary contains the drill name
and the number of player moves made from its starting position.

For the first **1.5 seconds**, only the result and summary are visible. The action
space is reserved so the dialog does not jump when the buttons appear. Hidden
actions receive no touch, keyboard or screen-reader input. A finger pressed
before they appear cannot release onto a newly available button. Tapping outside
the dialog or using Android Back dismisses it immediately, including during the
pause, leaving the finished board visible without saving or starting another drill.

When the pause ends:

- **Retry** (outlined) and **New position** (filled) are equal-width main buttons.
- **Analysis Board**, **Save game** and **Drill menu** are labeled icon actions below.

All actions use the existing GamePage handlers. Drill menu returns to setup without
saving or a history-loss confirmation. Save game remains explicit. Regular-game
result actions and their timing are unchanged.

A wrapped drill hint also reserves its extra line height in the compact portrait
layout. This prevents a small existing overflow at 200% text. Single-line hints,
regular-game sizing, landscape/tablet sidebars and board mechanics are unchanged.

## Actual host renders

Rendered from the Flutter widgets on this branch, without an Android build.

| Drill menu | First 1.5 seconds | Actions visible |
| --- | --- | --- |
| ![Setup with Home](images/drill-reset-results/phone-setup.png) | ![Result before buttons appear](images/drill-reset-results/phone-result-pause.png) | ![Grouped result actions](images/drill-reset-results/phone-completed.png) |

## Verification scope

Host regressions cover real reset confirmation/cancellation, retained games and
recoverable moves/clocks, current defaults for every drill, rapid taps and a
pointer spanning the 1.5-second boundary, outside dismissal before and after the
reveal without changing the final position, both player colors, all result actions,
leaving during the pause, and all ten locales at 200% text on compact phones,
landscape phones and tablets. Host renders show actual Flutter widgets; they do
not substitute for later APK/device qualification.

This is a Preview-only drill follow-up. Stable 2.6 has no drill preferences or
result screen to patch; it receives this work through the separate 2.7 promotion.
No shared build, CI, verification or cleanup tooling changes require a companion PR.
