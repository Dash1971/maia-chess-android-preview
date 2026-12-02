import 'package:dartchess/dartchess.dart';
import 'package:fast_immutable_collections/fast_immutable_collections.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/src/lichess/model/common/node.dart';
import 'package:maia_chess/src/lichess/model/common/uci.dart';

void main() {
  // Data-addressing evidence for the existing Maia gestures; this is not a UI
  // implementation or approval to replace the existing Review composition.
  (UciPath, UciPath) destinations(UciPath selected, UciPath mainline) {
    var divergence = selected;
    while (!mainline.contains(divergence)) {
      divergence = divergence.penultimate;
    }
    return (divergence, mainline.truncate(divergence.size + 1));
  }

  test(
    'native paths identify the outermost mainline divergence in nested lines',
    () {
      final root = Root.fromPgnGame(
        PgnGame.parsePgn(
          '1. e4 e5 (1... c5 2. Nf3 (2. Nc3 d6 3. f4) Nc6) 2. Nf3 Nc6 *',
        ),
      );
      final selected = UciPath.fromUciMoves([
        'e2e4',
        'c7c5',
        'b1c3',
        'd7d6',
        'f2f4',
      ]);
      final (left, right) = destinations(selected, root.mainlinePath);
      expect(root.nodeAt(left).position.ply, 1);
      expect(root.branchAt(right)!.sanMove.san, 'e5');
      expect(root.nodeAt(selected).position.ply, 5);
      expect(root.children.single.children, hasLength(2));
    },
  );

  for (final playedLength in [0, 1, 3]) {
    test(
      'a native played-path boundary distinguishes an unplayed terminal tail ($playedLength)',
      () {
        final root = Root.fromPgnMoves('e4 c5 Nf3 d6');
        final played = root.mainlinePath.truncate(playedLength);
        final selected = root.mainlinePath;
        expect(root.isOnMainline(selected), isTrue);
        final (left, right) = destinations(selected, played);
        expect(left, played);
        expect(right, played);
        expect(root.nodesOn(played).length, playedLength + 1);
        // The complete editable tree is still available, without claiming every
        // first-child node was actually played in the source game.
        expect(root.mainline.length, 4);
      },
    );
  }

  test('native merges retain distinct metadata-only comments', () {
    final left = Root.fromPgnGame(PgnGame.parsePgn('1. e4 {[%eval 0.23]} *'));
    final right = Root.fromPgnGame(
      PgnGame.parsePgn('1. e4 {[%clk 0:01:01.002]} *'),
    );
    left.merge(right);
    final comments = left.children.single.comments!;
    expect(comments.any((c) => c.eval != null), isTrue);
    expect(
      comments.any((c) => c.clock == const Duration(milliseconds: 61002)),
      isTrue,
    );
    final reopened = Root.fromPgnGame(PgnGame.parsePgn(left.makePgn()));
    expect(
      reopened.children.single.comments!.any((c) => c.eval != null),
      isTrue,
    );
    expect(reopened.children.single.clock, const Duration(milliseconds: 61002));
  });

  test('native import/export and promote/delete preserve annotations and precise clocks', () {
    const fen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR b KQkq - 0 8';
    final game = PgnGame.parsePgn(
      '[SetUp "1"]\n[FEN "$fen"]\n[Date "2001.02.03"]\n\n'
      '{Root note [%eval 0.20]} 8... e5 \$14 '
      '{Keep prose [%clk 0:01:01.002] [%eval -0.10]} '
      '9. Nf3 ( {Branch starts} 9. Nc3 \$1 {Branch note} ) Nc6 *',
    );
    final root = Root.fromPgnGame(game);
    final e5 = root.children.single;
    expect(e5.clock, const Duration(milliseconds: 61002));
    final side = UciPath.fromUciMoves(['e7e5', 'b1c3']);
    final oldMain = UciPath.fromUciMoves(['e7e5', 'g1f3']);
    root.promoteAt(side, toMainline: true);
    expect(root.mainline.map((branch) => branch.sanMove.san), ['e5', 'Nc3']);
    root.deleteAt(oldMain);
    final pgn = root.makePgn(
      game.headers.lock,
      game.comments.map(PgnComment.fromPgn).toIList(),
    );
    final reopened = PgnGame.parsePgn(pgn);
    expect(reopened.headers['FEN'], fen);
    expect(reopened.headers['Date'], '2001.02.03');
    final reloaded = Root.fromPgnGame(reopened);
    expect(reloaded.children.single.clock, const Duration(milliseconds: 61002));
    expect(reloaded.mainline.map((branch) => branch.sanMove.san), [
      'e5',
      'Nc3',
    ]);
    for (final text in [
      'Root note',
      'Keep prose',
      'Branch starts',
      'Branch note',
      r'$14',
      r'$1',
      '[%eval',
    ]) {
      expect(pgn, contains(text));
    }
    expect(pgn, isNot(contains('Nf3')));
  });
}
