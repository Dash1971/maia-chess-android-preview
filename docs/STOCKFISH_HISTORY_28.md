# Stockfish line context — Preview 2.8 draft

Issue #395. Lichess reference: `EvalWork.initialPosition` plus `steps` and
`Engine._positionCommand` at `d675ab834b246d1fffdb8b4e7ee770738929533d`.
See [work.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/engine/work.dart)
and [engine.dart](https://github.com/lichess-org/mobile/blob/d675ab834b246d1fffdb8b4e7ee770738929533d/lib/src/model/engine/engine.dart).

Selected-position, refinement, full-game and annotation-verification searches
carry an immutable root FEN plus actual moves on the requested native path.
The same command identity keys pending and completed analysis results, so two
paths to the same FEN cannot share repetition-sensitive scores. Repeated FENs
in a batch retain their own prefix; no history is guessed from FEN snapshots.
A standalone evaluator without a supplied tree retains its FEN-only request.
Maia history inputs, premoves, clocks and classification thresholds are unchanged.

This is a narrow adaptation of the upstream work contract, not a port of its
online engine/provider architecture. The existing serial queue, cancellation,
search budgets and native failure recovery remain. Native Android repetition
qualification is pending; host protocol fixtures are not a real-engine pass.
