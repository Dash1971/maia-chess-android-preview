import 'dart:io';
import 'dart:typed_data';

import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as dc;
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
    final menu = find.byKey(const ValueKey('analysis-flip-button'));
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
    pgnViewerMode = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  for (final collection in [false, true]) {
    testWidgets(
      'external ${collection ? 'collection' : 'single game'} is an isolated viewer',
      (tester) async {
        final store = (await tester.runAsync(() async {
          final dir = await Directory.systemTemp.createTemp('maia-viewer-');
          final repository = SessionRepository.forTesting(dir);
          await repository.save({'type': 'game', 'pgn': '1. c4 c5 *'});
          await repository.startNew();
          await repository.save({'type': 'game', 'pgn': '1. d4 d5 *'});
          return repository;
        }))!;
        ActiveSessionStore.setTestRepository(store);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          await store.directory.delete(recursive: true);
        });
        Map<String, List<int>> files() => {
          for (final file
              in store.directory.listSync(recursive: true).whereType<File>())
            file.path: file.readAsBytesSync(),
        };
        final originalFiles = files();
        SharedPreferences.setMockInitialValues({
          appLanguagePreferenceKey: 'unsupported-locale',
          'analysisElo': 500,
          'secondMaiaEloV1': 500,
          'gameAnalysisQualityV1': 'unsupported-quality',
          'diagnosticEntriesV1': <String>['keep diagnostic'],
        });
        final preferences = await SharedPreferences.getInstance();
        Map<String, Object?> prefs() => {
          for (final key in preferences.getKeys()) key: preferences.get(key),
        };
        final originalPrefs = prefs();
        final calls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              calls.add(call.method);
              if (call.method == 'getPendingPgn') {
                return '$variationNavigationPgn${collection ? '\n\n[Event "Second"]\n1. e4 e5 *' : ''}';
              }
              if (call.method == 'predict') return Float32List(4352);
              return null;
            });
        var exits = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') exits++;
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null),
        );
        pgnViewerMode = true;
        MaiaInferenceQueue.resetForTesting();
        await tester.pumpWidget(const MaiaChessApp());
        if (collection) {
          await pumpUntil(
            tester,
            () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
          );
          expect(find.byType(GamePage, skipOffstage: false), findsNothing);
          await tester.tap(find.byKey(const ValueKey('pgn-game-0')));
        }
        await _waitForImport(tester);
        expect(find.byType(GamePage, skipOffstage: false), findsNothing);
        expect(find.byIcon(Icons.home_outlined), findsNothing);
        expect(find.byKey(const ValueKey('continue-playing')), findsNothing);
        expect(
          find.byKey(const ValueKey('run-computer-analysis')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('analysis-actions-menu')),
          findsNothing,
        );
        // Explore a new side line using the same board as ordinary Analysis.
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
          dc.NormalMove.fromUci('d2d4'),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<cg.Chessboard>(find.byType(cg.Chessboard))
              .controller
              .game
              .fen,
          AnalysisSession.fromPgn('1. d4 *').positions.last,
        );
        await tester.tapAndSettle(
          find.byKey(const ValueKey('analysis-flip-button')),
        );
        expect(calls, contains('predict'));
        expect(
          calls.where(
            (name) => [
              'dataDirectory',
              'release',
              'savePgnFile',
              'samplingMetadata',
            ].contains(name),
          ),
          isEmpty,
        );
        await tester.tap(find.byTooltip('Back').last);
        if (collection) {
          await pumpUntil(
            tester,
            () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
          );
          expect(find.byType(PgnGamesPage), findsOneWidget);
          expect(exits, 0);
          await tester.binding.handlePopRoute();
        }
        await pumpUntil(tester, () => exits == 1);
        expect(exits, 1);
        expect(files(), originalFiles);
        expect(prefs(), originalPrefs);
        expect(tester.takeException(), isNull);
        await tester.pumpWidgetAndSettle(const SizedBox.shrink());
      },
    );
  }

  for (final nativeFailure in [false, true]) {
    testWidgets(
      'viewer ${nativeFailure ? 'read' : 'parse'} error can return to sender',
      (tester) async {
        pgnViewerMode = true;
        var exits = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == 'getPendingPgn') {
                if (nativeFailure) {
                  throw PlatformException(code: 'pgn_read_failed');
                }
                return '1. e5 *';
              }
              return null;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') exits++;
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.pumpWidget(const MaiaChessApp());
        await pumpUntil(
          tester,
          () => find.text('Could not open PGN.').evaluate().isNotEmpty,
        );
        expect(find.byType(GamePage, skipOffstage: false), findsNothing);
        expect(find.byType(AnalysisBoardPage), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await pumpUntil(tester, () => exits == 1);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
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
