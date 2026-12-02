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

  for (final collection in [false, true]) {
    testWidgets(
      '${collection ? 'collection Home' : 'single-game Back'} preserves recovery semantics',
      (tester) async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              maiaEngineChannel,
              (call) async => call.method == 'openPgnFile'
                  ? '1. e4 e5 *${collection ? '\n\n1. d4 d5 *' : ''}'
                  : null,
            );
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, null),
        );
        final navigator = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navigator,
            navigatorObservers: [maiaRouteObserver],
            home: Builder(
              builder: (context) => TextButton(
                child: const Text('Open analysis'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => AnalysisBoardPage(
                      initialSession: AnalysisSession.fromPgn('1. c4 *'),
                      initialFlipped: true,
                      maiaElo: 1600,
                      evaluator: (_) async => const StockfishReview(0, ''),
                      maiaEvaluator: (_, _) async => null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open analysis'));
        await tester.pumpAndSettle();
        final original = tester.state(find.byType(ReviewPage));
        final checkpoint = await ActiveSessionStore.load();
        await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open PGN file'));
        if (collection) {
          await waitFor(
            tester,
            () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
          );
          await tester.tap(find.byKey(const ValueKey('pgn-game-0')));
        }
        await waitFor(
          tester,
          () =>
              find.byType(ReviewPage).evaluate().length == 1 &&
              tester
                      .widget<ReviewPage>(find.byType(ReviewPage))
                      .sanMoves
                      .first ==
                  'e4',
        );
        expect(
          find.byType(AnalysisBoardPage, skipOffstage: false),
          findsNWidgets(2),
        );
        if (collection) {
          await ActiveSessionStore.clear();
          navigator.currentState!.popUntil((route) => route.isFirst);
          await tester.pumpAndSettle();
          expect(find.text('Open analysis'), findsOneWidget);
          expect(await ActiveSessionStore.load(), isNull);
        } else {
          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(ReviewPage)), same(original));
          expect(await ActiveSessionStore.load(), checkpoint);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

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
          expect(
            find.byType(PgnGamesPage, skipOffstage: false),
            findsOneWidget,
          );
          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          expect(find.byType(PgnGamesPage), findsOneWidget);
          expect(await ActiveSessionStore.load(), checkpoint);
          await tester.tap(find.byKey(const ValueKey('pgn-game-0')));
          await waitFor(
            tester,
            () => find.byType(ReviewPage).evaluate().isNotEmpty,
          );
          expect(tester.widget<ReviewPage>(find.byType(ReviewPage)).sanMoves, [
            'e4',
            'e5',
          ]);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(ReviewPage)), same(state));
          expect(await ActiveSessionStore.load(), checkpoint);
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
        () => PgnCollection.listForAnalysis(
          '[White "Same"]\n[Event "Alpha"]\n\n1. e4 *\n\n'
          '[White "Same"]\n[Event "Needle"]\n\n1. d4 *\n\n'
          '1. c4 *\n\n1. Nf3 *\n\n1. a3 *\n\n1. h3 *',
        ),
      ))!;
      AnalysisSession? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PgnGamesPage(
                      collection: collection,
                      onAnalyze: (session) async {
                        selected = session;
                      },
                    ),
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
      await waitFor(tester, () => selected != null);
      expect(selected!.sanMoves, ['d4']);
      expect(find.byKey(const ValueKey('pgn-game-1')), findsOneWidget);
      expect(find.text('nEeDlE'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'lazy listing skips move validation and preserves robust framing',
    () async {
      const source =
          '[Event "Good"]\n\n'
          '1. e4 {Keep\n\n[Event "Not a game"]\n1-0} e5 (1... c5) *\n\n'
          '[Event "Illegal"]\n\n1. e5 *\n\n'
          '1. c4 *';
      final list = await PgnCollection.listForAnalysis(source);
      expect(list.games, hasLength(3));
      expect(list.headers[0]['Event'], 'Good');
      expect(list.headers[1]['Event'], 'Illegal');
      expect(list.headers[2], isEmpty);
      expect(AnalysisSession.fromPgn(list.games.first).sanMoves, ['e4', 'e5']);
      expect(
        () => AnalysisSession.fromPgn(list.games[1]),
        throwsFormatException,
      );
      expect(AnalysisSession.fromPgn(list.games[2]).sanMoves, ['c4']);
      await expectLater(PgnCollection.parse(source), throwsFormatException);
      await expectLater(
        PgnCollection.listForAnalysis(
          'é' * (AnalysisSession.maxPgnBytes ~/ 2 + 1),
        ),
        throwsFormatException,
      );
    },
  );

  testWidgets('bad selected game leaves the chooser usable for another game', (
    tester,
  ) async {
    final collection = (await tester.runAsync(
      () => PgnCollection.listForAnalysis(
        '[Event "Bad"]\n\n1. e5 *\n\n'
        '[Event "Good"]\n\n1. c4 e5 *',
      ),
    ))!;
    AnalysisSession? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: PgnGamesPage(
          collection: collection,
          onAnalyze: (session) async {
            selected = session;
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('pgn-game-0')));
    await waitFor(
      tester,
      () => find
          .text('Could not load the PGN game. Check the file or pasted text.')
          .evaluate()
          .isNotEmpty,
    );
    expect(selected, isNull);
    expect(find.byType(PgnGamesPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pgn-game-1')));
    await waitFor(tester, () => selected != null);
    expect(selected!.sanMoves, ['c4', 'e5']);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('metadata, search and scroll survive analysis and Back', (
    tester,
  ) async {
    final collection = (await tester.runAsync(
      () => PgnCollection.listForAnalysis(
        List.generate(
          30,
          (i) =>
              '[White "Same $i"]\n[WhiteTitle "GM"]\n'
              '[WhiteElo "2500"]\n[Black "Opponent"]\n[BlackTitle "IM"]\n'
              '[BlackElo "2400"]\n[Result "1-0"]\n[Event "Needle"]\n'
              '[Round "3"]\n[Site "Tokyo"]\n[Date "2026.12.02"]\n\n1. e4 1-0',
        ).join('\n\n'),
      ),
    ))!;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: PgnGamesPage(
          collection: collection,
          onAnalyze: (session) async {
            await navigator.currentState!.push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('Selected analysis')),
                ),
              ),
            );
          },
        ),
      ),
    );
    expect(
      find.text('GM Same 0 (2500) vs IM Opponent (2400) 1-0'),
      findsOneWidget,
    );
    expect(find.text('Needle (3) • Tokyo • 2026.12.02'), findsWidgets);
    await tester.enterText(
      find.byKey(const ValueKey('pgn-games-search')),
      'Needle',
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('pgn-game-20')),
      350,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).last);
    final offset = scroll.position.pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('pgn-game-20')));
    await waitFor(
      tester,
      () => find.text('Selected analysis').evaluate().isNotEmpty,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Needle'), findsOneWidget);
    expect(scroll.position.pixels, offset);
    expect(find.byKey(const ValueKey('pgn-game-20')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
