# Endgame drills — Preview 2.7 draft

Status: implementation proposed in a draft PR. Not yet published. See
[issue #285 and the reviewed specification](https://github.com/Dash1971/maia-chess-android-preview/issues/285#issuecomment-7250859581).
The entry uses the Home tools menu introduced by [scanner PR #283](https://github.com/Dash1971/maia-chess-android-preview/pull/283).

## Use

Open **Home → ⋮ → Endgame drills**. Choose a drill, Maia strength and time.
Your color is assigned automatically, with your pieces at the bottom.
The ordinary Home screen’s White/Black/Random controls do not apply to drills.

| Mating drills | Pawn-technique drills |
| --- | --- |
| Queen vs. king | Two connected pawns vs. king |
| Two queens vs. king | Rook and pawn vs. king |
| Queen and rook vs. king | Rook and three connected pawns vs. rook |
| Two rooks vs. king | Lucena |
| Rook vs. king | Philidor |
| Two bishops vs. king | |
| Bishop and knight vs. king | |

Both kings are included. **No pawns** defaults off for the seven mating drills;
checking it removes the optional pawns. The other five drills always keep their
required pawn structures. Lucena practices converting the win; Philidor practices
holding the draw. A win also succeeds in Philidor. Promotion alone does not end
an exercise: play continues until the game ends.

**New position** starts another position of the same drill, strength, time and
pawn setting, with a newly assigned color. **Retry** repeats the exact starting
position and color with a fresh clock. Neither action prompts you to save.

Your clock runs only on your turn. Maia inference time is excluded and no
artificial human-move delay is added. Choose a preset, Unlimited, or a custom
1–3600 seconds with a 0–30 second increment. Timeouts end the practice attempt;
they do not invent a chess win/loss, so the PGN remains unfinished (`*`).
Draws and checkmates retain their real chess results.

Back pauses and returns to drill setup. Resume restores the same attempt.
Backgrounding also pauses it. Analysis opens the existing Analysis Board and
leaves the drill paused when you return.

## Saving

Drills **never save automatically to Recent games**. To keep an attempt, choose
**⋮ → Save game**. A brief “Saved to Recent games” message confirms it. Saving
again updates that entry. If you later continue the saved copy as a normal game,
its later moves are preserved when saving the practice copy again.

The separate drill checkpoint is only for recovery and Resume; it is not a
Recent games entry. Save PGN file, Share PGN and Copy PGN use the existing
Include analysis option. Saved evaluations and move annotations are retained.
Opening or importing a drill PGN elsewhere does not automatically start a timed drill.

## Variety and offline use

Bare mating drills generate fresh legal positions within a restricted winning
family, using bounded retries and certified fallbacks. Each pawn/technique variant
has **256 base positions plus their file reflections: 512 distinct layouts**.
Either color can be assigned; color swaps are not counted toward the 512.
The last 16 starts are excluded from New position; Retry deliberately repeats one.

All constrained starts have development-time tablebase certificates for the
intended win/draw result. Philidor contains equal coverage of its third-rank
barrier and rear-check transition. These are practical games against Maia,
whose moves may differ from textbook defense. There is no forced solution line.

The app uses its existing Maia model. It downloads no tablebases or new model,
and makes no tablebase requests. Position strings total about 105 KiB before
compilation/compression. Tests, certificates and documentation are not bundled
as app assets; an APK size measurement remains pending an authorized build.

These are standard checkmate patterns and endgame techniques. We create our own
positions and do not redistribute course PGNs, annotations or lesson lines.
Players interested in learning the techniques may want to explore **Aman
Hambleton’s Checkmate Fundamentals**, a paid course. No purchase is needed for
the drills.

## Host renders

These show the actual Flutter widgets rendered by host tests, not an Android
build or a claim of physical-tablet testing.

<table><tr><th>Setup</th><th>Play</th><th>Explicit Save game</th></tr>
<tr><td><img src="images/endgame-drills/phone-setup.png" width="230" alt="Drill setup with No pawns unchecked and no color selector"></td>
<td><img src="images/endgame-drills/phone-playing.png" width="230" alt="Phone play with a player-only clock and New position"></td>
<td><img src="images/endgame-drills/phone-menu.png" width="230" alt="Three-dot menu with New position, Retry, Analysis Board and Save game"></td></tr></table>

![Tablet play with a fixed board and controls on the right](images/endgame-drills/tablet-playing.png)

## Authoring and checks

`endgame_positions.dart` is a small independent rules/generation library; the
controller and UI are parts of `main.dart`. The existing board renderer, move
sampling, premove sequence, feedback, PGN exporter and analysis screen are reused.
The ordinary game clock, eboard support and release tooling are unchanged.
This is Preview-only work until a later Stable promotion.

Certificates are in `test/fixtures/endgames.json`. A tablebase legal-move response
certifies the resulting position from its new side to move. Our worker replays
that move, rejects captures/material changes, check, terminal positions and mate
in one, and validates the named technique. Each record retains its source FEN,
move and date. File reflection and half-turn/color swap preserve WDL; tests
validate every shipped transform. Fresh starts reset the halfmove clock to zero.

The generated-family corpus is independently checked against tablebases and
pinned in `test/fixtures/endgame_generated_wdl.json`. The 70,000 deterministic
generation tests check structural legality and repeat handling; they are not
70,000 live tablebase queries. Normal host tests run offline from pinned data.

For an explicit authoring refresh, use task-owned temporary outputs:

```sh
dart run tool/author_endgame_candidates.dart > /tmp/endgame-candidates.json
dart run tool/sample_generated_endgames.dart > /tmp/endgame-generated.json
python3 tool/certify_endgame_banks.py /tmp/endgame-candidates.json \
  --cache /tmp/endgame-wdl-cache.json --dart /path/to/dart \
  --generated-corpus /tmp/endgame-generated.json
flutter test test/endgame_positions_test.dart test/endgame_drill_controller_test.dart \
  test/endgame_drill_storage_test.dart test/endgame_drill_widget_test.dart
```

The authoring command explicitly uses the public
[Lichess tablebase API](https://github.com/lichess-org/lila-tablebase#http-api),
with bounded requests and rate-limit backoff. It downloads no tablebase files.
Android/model integration and device smoke testing remain for an authorized build.
