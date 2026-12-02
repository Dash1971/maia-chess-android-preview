import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final cancel in [true, false]) {
    testWidgets(
      'pasted collection ${cancel ? 'cancellation preserves the source' : 'opens the chosen annotated game'}',
      (tester) async {
        final original = AnalysisSession.fromPgn('1. c4 e5 *');
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [maiaRouteObserver],
            home: AnalysisBoardPage(
              initialSession: original,
              initialCurrentFen: original.positions.last,
              initialFlipped: true,
              maiaElo: 1600,
              evaluator: (_) async => const StockfishReview(0, ''),
              maiaEvaluator: (_, _) async => null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final state = tester.state(find.byType(ReviewPage));
        final checkpoint = await ActiveSessionStore.load();
        await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Load PGN'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          '[Event "First"]\n[White "One"]\n\n1. e4 e5 *\n\n'
          '[Event "Second"]\n[White "Two"]\n\n1. d4 {Keep my note} d5 (1... Nf6) *',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Load'));
        await waitFor(
          tester,
          () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
        );
        expect(await ActiveSessionStore.load(), checkpoint);
        if (cancel) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(ReviewPage)), same(state));
          expect(await ActiveSessionStore.load(), checkpoint);
        } else {
          await tester.tap(find.byKey(const ValueKey('pgn-game-1')));
          await waitFor(
            tester,
            () =>
                find.byType(PgnGamesPage).evaluate().isEmpty &&
                tester
                        .widget<ReviewPage>(find.byType(ReviewPage))
                        .sanMoves
                        .first ==
                    'd4',
          );
          final page = tester.widget<ReviewPage>(find.byType(ReviewPage));
          expect(page.sanMoves, ['d4', 'd5']);
          expect(page.pgn, contains('Keep my note'));
          expect(page.pgn, contains('Nf6'));
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'search keeps source indices for duplicate names and headerless games',
    (tester) async {
      final collection = (await tester.runAsync(
        () => PgnCollection.parse(
          '[White "Same"]\n[Event "Alpha"]\n\n1. e4 *\n\n'
          '[White "Same"]\n[Event "Needle"]\n\n1. d4 *\n\n'
          '1. c4 *\n\n1. Nf3 *\n\n1. a3 *\n\n1. h3 *',
        ),
      ))!;
      int? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selected = await Navigator.of(context).push<int>(
                  MaterialPageRoute(
                    builder: (_) => PgnGamesPage(collection: collection),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('pgn-games-search')),
        'nEeDlE',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pgn-game-0')), findsNothing);
      expect(find.byKey(const ValueKey('pgn-game-1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pgn-game-1')));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
