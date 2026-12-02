import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/node.dart' as nt;
import 'package:maia_chess/src/lichess/model/common/san_move.dart';
import 'package:maia_chess/src/lichess/model/common/uci.dart';

void main() {
  test(
    'node admission matches load/copy and permits existing moves at capacity',
    () {
      final tree = NativeTree.fromPgn('*');
      final queue = <nt.Node>[tree.root];
      var count = 0;
      for (var index = 0; count < NativeTree.maxNodes - 1; index++) {
        final parent = queue[index];
        final move = standardLegalMoves(parent.position).first;
        final (position, san) = parent.position.makeSan(move);
        for (
          var child = 0;
          child < 20 && count < NativeTree.maxNodes - 1;
          child++
        ) {
          final branch = nt.Branch(
            position: position,
            sanMove: SanMove(san, move),
          );
          parent.addChild(branch);
          queue.add(branch);
          count++;
        }
      }
      expect(tree.nodeCount, NativeTree.maxNodes - 1);
      final existing = tree.root.children.first.sanMove.move;
      final moves = standardLegalMoves(tree.root.position)
          .where((m) => m != existing)
          .take(2)
          .toList();
      expect(tree.canAddMoveAt(UciPath.empty, moves[0]), true);
      tree.addMoveAt(UciPath.empty, moves[0]);
      expect(tree.nodeCount, NativeTree.maxNodes);
      expect(tree.canAddMoveAt(UciPath.empty, moves[1]), false);
      expect(
        () => tree.addMoveAt(UciPath.empty, moves[1]),
        throwsFormatException,
      );
      expect(tree.nodeCount, NativeTree.maxNodes);
      expect(tree.canAddMoveAt(UciPath.empty, existing), true);
      tree.addMoveAt(UciPath.empty, existing);
      expect(tree.nodeCount, NativeTree.maxNodes);
      expect(tree.copy().nodeCount, NativeTree.maxNodes);
      expect(NativeTree.fromJson(tree.toJson()).nodeCount, NativeTree.maxNodes);
    },
  );

  test('wire ordinals are exact and validate every segment independently of live IDs', () {
    final tree = NativeTree.fromPgn('1. e4 {first} (1. e4 {second} e5) *');
    final second = tree.root.children[1];
    final path = UciPath.fromId(second.id) + second.children.single.id;
    tree.playedPath = path;
    tree.root.promoteAt(path, toMainline: true);
    expect(tree.toJson()['version'], 2);
    expect(tree.writePath(path), [0, 0]);
    final reopened = NativeTree.fromJson(tree.toJson());
    expect(
      reopened.root.branchAt(reopened.readPath([0])!)!.comments!.single.text,
      'second',
    );
    for (final invalid in [
      [-1],
      [2],
      [0, 1],
      [0, '0'],
      path.value,
    ]) {
      expect(() => reopened.readPath(invalid), throwsFormatException);
    }
    expect(
      () => NativeTree.fromJson({...tree.toJson(), 'version': 1}),
      throwsA(isA<UnsupportedSessionFormatException>()),
    );
  });
}
