import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';

void main() {
  test('PGN and native sessions expose detached immutable move snapshots', () {
    final tree = NativeTree.fromPgn('1. e4 {Original note} *');
    final snapshots = [
      AnalysisSession.fromPgn(tree.export()),
      AnalysisSession.fromTree(tree),
    ];
    tree.recordLine(['e4', 'e5'], []);
    expect(tree.root.mainline, hasLength(2));
    for (final snapshot in snapshots) {
      expect(snapshot.sanMoves, ['e4']);
      expect(snapshot.uciMoves, ['e2e4']);
      expect(snapshot.positions, hasLength(2));
      expect(snapshot.pgn, contains('Original note'));
      expect(snapshot.pgn, isNot(contains('e5')));
      for (final values in [
        snapshot.positions,
        snapshot.uciMoves,
        snapshot.sanMoves,
      ]) {
        expect(() => values[0] = 'mutated', throwsUnsupportedError);
      }
    }
  });
}
