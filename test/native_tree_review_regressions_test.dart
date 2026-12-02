import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final editable in [false, true]) {
    for (final action in ['Promote variation', 'Make main line']) {
      testWidgets('$action preserves the played endpoint, editable=$editable', (
        tester,
      ) async {
        final tree = NativeTree.fromPgn('1. e4 (1. d4 d5) e5 2. Nf3 *');
        tree.playedPath = tree.playedPath.truncate(1);
        final session = AnalysisSession.fromTree(tree);
        NativeTree? saved;
        await tester.pumpWidget(
          MaterialApp(
            home: ReviewPage(
              positions: session.positions,
              uciMoves: session.uciMoves,
              sanMoves: session.sanMoves,
              pgn: session.pgn,
              playerIsWhite: true,
              initialTree: tree,
              editableMainline: editable,
              onHome: () => true,
              evaluator: (_) async => const StockfishReview(0, 'a2a3'),
              onSessionChanged: (_, _, value, _, _) async {
                saved = value.copy();
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('d4'));
        await tester.longPress(find.text('d4').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
        expect(saved, isNotNull);
        expect(saved!.playedPath.size, 1);
        expect(saved!.mainline.sanMoves, [editable ? 'd4' : 'e4']);
        final reopened = NativeTree.fromJson(saved!.toJson());
        expect(reopened.mainline.sanMoves, saved!.mainline.sanMoves);
        expect(reopened.export(), contains('Nf3'));
        await tester.longPress(find.byKey(const ValueKey('next-move-button')));
        await tester.pumpAndSettle();
        expect(saved!.playedPath.size, 1);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }
}
