# Electronic boards

Mobile Maia supports Chessnut Air/Go and Pro, and Square Off Grand Kingdom.
Phone-only play needs no Bluetooth hardware. Open the Bluetooth/board controls
on Home, connect, choose a board if several are found, then match and confirm
the physical setup before starting.

Board games are untimed. Wait for the physical board to confirm a move before
continuing; a piece still being lifted or a half-completed castle is not a
completed input. If the app requests correction, use the position/LED guidance
rather than starting another game.

## Chessnut

Play on the sensed board and follow the lights for Maia's reply. Reconnect
checks the physical position before continuing, including pending move/takeback
lights. **Play in app** transfers the same game to phone input with its moves,
variations and rating.

Chessnut can also continue a valid selected analysis position through
**Continue from here**. Match the complete position, including whose turn it is,
and confirm the setup. Direct physical editing in Analysis and timed board games
are not supported.

The board's **NEW GAME** button opens the normal reset confirmation; a second
press can confirm it. The game remains on screen while placement guidance
prepares the new position. Phone continuation remains available.

## Grand Kingdom

Start from the standard position and confirm the physical setup. Maia moves use
the board's motors during that uninterrupted game. For a Maia promotion,
replace the piece and confirm it in the app.

After interrupted motor movement, takeback or a midgame restore, continue on the
phone. Arbitrary-position motor setup, automatic replay and midgame motor
reconnection are not supported; those actions must not trigger stale movement.

## Draws and troubleshooting

Electronic-board play concludes a reached threefold repetition after physical
move confirmation, avoiding a separate phone claim. Other draw rules remain
available through the normal game flow. If a connection/setup cannot complete,
use the offered retry or phone-continuation action. Reports should name the
board model, app/Android version and steps; review exported diagnostics first.

Maia-specific choices: [board support](LICHESS_DIFFERENCES.md#d07),
[reset](LICHESS_DIFFERENCES.md#d33), [Chessnut continuation](LICHESS_DIFFERENCES.md#d34)
and [board repetition](LICHESS_DIFFERENCES.md#d59).
Implementation: [Architecture](ARCHITECTURE.md#game-ownership-and-lifecycle).
