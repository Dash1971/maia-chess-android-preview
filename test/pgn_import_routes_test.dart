import 'dart:io';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/variation_navigation_game.dart';
import 'fixtures/widget_actions.dart';
import 'fixtures/pump_io.dart';

Future<void> _waitForImport(WidgetTester tester) async {
  // Real isolates complete outside the widget test's fake clock.
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final pages = tester.widgetList<ReviewPage>(find.byType(ReviewPage));
    final menu = find.byKey(const ValueKey('analysis-actions-menu'));
    if (pages.any(
          (page) => page.source.mainline.sanMoves.lastOrNull == 'Ra4#',
        ) &&
        menu.evaluate().length == 1 &&
        ModalRoute.of(tester.element(menu))?.isCurrent == true &&
        tester.widget<IconButton>(menu).onPressed != null) {
      return;
    }
  }
  fail(
    'PGN import did not open the reported game; '
    '${tester.widgetList<Text>(find.byType(Text)).map((text) => text.data).whereType<String>().where((text) => text.contains("PGN"))}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  for (final collection in [false, true]) {
    testWidgets(
      'external ${collection ? 'collection over Analysis' : 'single game over editor'} keeps source on Back and clears on Home',
      (tester) async {
        final store = (await tester.runAsync(() async {
          final dir = await Directory.systemTemp.createTemp('maia-import-');
          final repo = SessionRepository(dir);
          if (!collection) {
            await repo.save({
              'type': 'game',
              'recentState': 'active',
              'pgn': '1. d4 d5 *',
            });
          }
          return repo;
        }))!;
        ActiveSessionStore.setTestRepository(store);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          await store.directory.delete(recursive: true);
        });
        var pending = false, ready = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == 'getPendingPgn') {
                ready = true;
                if (pending) {
                  pending = false;
                  return '$variationNavigationPgn${collection ? '\n\n[Event "Second"]\n1. e4 e5 *' : ''}';
                }
              }
              return null;
            });
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: [maiaRouteObserver],
            home: GamePage(
              reviewEvaluator: (_) async => const StockfishReview(0, ''),
              maiaEvaluator: (_, _) async => Float32List(4352),
            ),
          ),
        );
        Future<void> waitFor(bool Function() ready) async {
          for (var i = 0; i < 150 && !ready(); i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 20));
          }
          expect(ready(), true);
        }

        await waitFor(() => ready);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => collection
                ? AnalysisBoardPage(
                    initialSession: AnalysisSession.fromPgn(
                      '1. c4 {Source} c5 *',
                    ),
                    initialFlipped: true,
                    maiaElo: 1600,
                    evaluator: (_) async => const StockfishReview(0, ''),
                    maiaEvaluator: (_, _) async => null,
                  )
                : BoardEditorPage(
                    initialFen: 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
                    onAnalyze: (_) async {},
                  ),
          ),
        );
        await tester.pumpAndSettle();
        final parentType = collection ? AnalysisBoardPage : BoardEditorPage;
        final parent = tester.state(find.byType(parentType));
        await pumpIo(tester, ActiveSessionStore.load);
        final before = (await tester.runAsync(
          () => File('${store.directory.path}/active.json').readAsBytes(),
        ))!;
        Future<void> openExternal() async {
          pending = true;
          unawaited(
            tester.binding.defaultBinaryMessenger.handlePlatformMessage(
              maiaEngineChannel.name,
              maiaEngineChannel.codec.encodeMethodCall(
                const MethodCall('pgnReceived'),
              ),
              (_) {},
            ),
          );
          if (collection) {
            await waitFor(
              () =>
                  find.byType(PgnGamesPage).evaluate().length == 1 &&
                  ModalRoute.of(tester.element(find.byType(PgnGamesPage)))
                          ?.isCurrent ==
                      true &&
                  find
                      .byKey(const ValueKey('pgn-game-0'))
                      .hitTestable()
                      .evaluate()
                      .isNotEmpty,
            );
            expect(
              find.text('Import 2 games into Recent games?'),
              findsNothing,
            );
            await tester.tap(find.byKey(const ValueKey('pgn-game-0')));
          }
          await _waitForImport(tester);
          expect(await pumpIo(tester, store.recent), isEmpty);
          expect(find.text('Import 1 game into Recent games?'), findsNothing);
        }

        await openExternal();
        expect(
          (await tester.runAsync(
            () => File('${store.directory.path}/active.json').readAsBytes(),
          ))!,
          before,
        );
        await tester.tap(find.byTooltip('Back').last);
        await tester.pump();
        if (collection) {
          await waitFor(
            () =>
                find.byType(PgnGamesPage).evaluate().isNotEmpty &&
                find.byType(AnalysisBoardPage).evaluate().isEmpty,
          );
          await tester.tap(find.byTooltip('Back').last);
          await tester.pump();
        }
        await waitFor(
          () =>
              find.byType(parentType).evaluate().length == 1 &&
              ModalRoute.of(tester.element(find.byType(parentType)))
                      ?.isCurrent ==
                  true &&
              (collection || find.byType(AnalysisBoardPage).evaluate().isEmpty),
        );
        expect(tester.state(find.byType(parentType)), same(parent));
        expect(
          (await tester.runAsync(
            () => File('${store.directory.path}/active.json').readAsBytes(),
          ))!,
          before,
        );
        if (collection) {
          expect(
            tester
                .widget<ReviewPage>(find.byType(ReviewPage))
                .source
                .mainline
                .sanMoves,
            ['c4', 'c5'],
          );
        }
        await openExternal();
        // Continue from the playable position before the fixture's final mate.
        await tester.tapAndSettle(
          find.byKey(const ValueKey('previous-move-button')),
        );
        await tester.tapAndSettle(
          find.byKey(const ValueKey('analysis-actions-menu')),
        );
        await tester.ensureVisible(find.text('Continue from here'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continue from here'));
        await waitFor(
          () => find
              .byKey(const ValueKey('continuation-start-game'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
        await waitFor(() {
          final home = find.byKey(const ValueKey('game-home-button'));
          return home.evaluate().length == 1 &&
              home.hitTestable().evaluate().isNotEmpty &&
              tester.widget<IconButton>(home).onPressed != null &&
              ModalRoute.of(tester.element(home))?.isCurrent == true;
        });
        await tester.tapAndSettle(
          find.byKey(const ValueKey('game-home-button')),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        await pumpIo(tester, ActiveSessionStore.load);
        await tester.pumpAndSettle();
        await waitFor(
          () => find
              .byType(AnalysisBoardPage, skipOffstage: false)
              .evaluate()
              .isEmpty,
        );
        expect(find.byType(AnalysisBoardPage), findsNothing);
        expect(find.byType(BoardEditorPage), findsNothing);
        expect(find.byType(PgnGamesPage), findsNothing);
        expect(await pumpIo(tester, store.load), isNull);
        expect(
          (await pumpIo(
            tester,
            store.recent,
          )).where((game) => game.data['importedPgn'] == true),
          isEmpty,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidgetAndSettle(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'pasted PGN uses the background parser and retains its variations',
    (tester) async {
      await tester.pumpWidgetAndSettle(
        MaterialApp(
          home: AnalysisBoardPage(
            initialSession: AnalysisSession.start(),
            maiaElo: 1600,
            evaluator: (_) async => const StockfishReview(0, ''),
            maiaEvaluator: (_, _) async => null,
          ),
        ),
      );
      await tester.tapAndSettle(
        find.byKey(const ValueKey('analysis-actions-menu')),
      );
      await tester.tapAndSettle(find.text('Import PGN'));
      await tester.enterText(find.byType(TextField), variationNavigationPgn);
      await tester.tap(find.widgetWithText(FilledButton, 'Load'));
      await _waitForImport(tester);
      expect(find.text('Qc3'), findsOneWidget);
      expect(find.text('Bxf7+'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidgetAndSettle(const SizedBox.shrink());
    },
  );
}
