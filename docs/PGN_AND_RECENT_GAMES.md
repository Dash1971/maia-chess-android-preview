# PGN and Recent games

Open **Recent games** on Home to browse saved games. Finished games open in
Review; unfinished games played in Mobile Maia can resume. Imported games open
in Review, including games with an unfinished result; to play one on, go to
the last move and use **Continue from here**. Back from Review returns
to the same list position.

Each game is one row, as in Lichess's game list: an icon, the title, the date
underneath, and the result on the right, green for a win and red for a loss.
The result sits in a white box when you played White and a black box when you
played Black; an unfinished game shows a pause icon in its box. Games against
Maia are titled "vs Maia 1500". Drills show a target icon and other games a
clock. Imported games show an upload icon, the players' names, "Imported"
before the date and the result without a box.

The filter button in the top bar opens Lichess's filter sheet. Pick a side
(White or Black), any results (Wins, Losses, Draws) and any kinds of game
(Unfinished, Finished, Endgame drills, Imported), then Submit. Choices in one
group combine with "or" and groups combine with "and"; imported games have no
side or result of yours, so picking a side or result hides them. The badge
counts the groups in use, and Reset clears them. The filter lasts until you
leave Recent games.

Launch opens Home and puts an interrupted ordinary game in Recent as Unfinished.
Opening it resumes the saved state; it does not deduct closed-app wall time.
See [Play and clocks](PLAY_AND_CLOCKS.md). Unreadable future-format items can be
skipped and preserved while other games remain usable; follow the displayed notice.

## Import games

Use **Recent games → ⋮ → Import PGN** to add every game in a file. The action is
available for an empty list too. Import validates the collection before adding
it, skips duplicate games, and shows progress for longer operations. Different
headers, comments, clocks or variations can make otherwise similar games distinct.
Import does not replace a running game.

For analysis without adding games to Recent, use **Analysis → Open PGN file**
or paste through **Import PGN**. A multi-game document offers a searchable chooser;
selecting a game validates and opens it, and Back returns to the same chooser.
A single game opens directly. These analysis screens and their search state
remain in memory only.

Choose files through the app's own actions; incoming Android Open with/share
intents do not open PGNs in Mobile Maia. The shared document limit is **5 MiB**.
Binary or malformed input is rejected; common Unicode and Windows-1252 PGNs are
supported. One bad selected analysis game does not prevent trying another.

## Export and analysis

Long-press a Recent item or choose **Select games**, then select games or use
**Select all**. **Export games** offers **Save PGN file** and **Share PGN** as one
multi-game file in displayed order. Analysis/Review also offers **Copy PGN**.
Exports have the same 5 MiB limit.

**Include analysis** starts checked in the export menu. Unchecking it strips
computer evaluations and quality grades from the exported copy while retaining
comments, clocks, variations and other positional annotations. It does not erase
stored analysis. The choice lasts for that screen, not as a global preference.

PGN transfers chess content, not app preferences, sampling captures or live
clock/motor checkpoints. To move games between channels/installations, export
them, transfer the file, then import it in the receiving app.

Maia-specific choices: [saved content](LICHESS_DIFFERENCES.md#d15),
[Recent navigation](LICHESS_DIFFERENCES.md#d41), [import/export](LICHESS_DIFFERENCES.md#d44),
[unreadable items](LICHESS_DIFFERENCES.md#d65) and [decoding](LICHESS_DIFFERENCES.md#d68).
Implementation: [Architecture](ARCHITECTURE.md#pgn-entry-and-resource-boundaries).
