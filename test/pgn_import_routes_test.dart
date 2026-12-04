import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/variation_navigation_game.dart';
import 'fixtures/widget_actions.dart';

Future<void> _waitForImport(WidgetTester tester) async {
  // Real isolates complete outside the widget test's fake clock.
  for (var attempt = 0; attempt < 100; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    final pages = tester.widgetList<ReviewPage>(find.byType(ReviewPage));
    if (pages.any(
      (page) => page.source.mainline.sanMoves.lastOrNull == 'Ra4#',
    )) {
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

  for (final accept in [false, true]) {
    testWidgets(
      'external single PGN asks before Recent import (accept=$accept)',
      (tester) async {
        final store = (await tester.runAsync(() async {
          final dir = await Directory.systemTemp.createTemp('maia-import-');
          final repo = SessionRepository(dir);
          await repo.save({
            'type': 'game',
            'recentState': 'active',
            'pgn': '1. d4 d5 *',
          });
          return repo;
        }))!;
        ActiveSessionStore.setTestRepository(store);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          await store.directory.delete(recursive: true);
        });
        var pending = false;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == 'getPendingPgn' && pending) {
                pending = false;
                return variationNavigationPgn;
              }
              return null;
            });
        await tester.pumpWidget(const MaterialApp(home: GamePage()));
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        // Deliver while an editor route is topmost; its source must stay open.
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => BoardEditorPage(
              initialFen:
                  'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
              onAnalyze: (_) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final before = (await tester.runAsync(
          () => File('${store.directory.path}/active.json').readAsString(),
        ))!;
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
        for (
          var i = 0;
          i < 100 && find.byType(AlertDialog).evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('Import 1 game into Recent games?'), findsOneWidget);
        expect((await tester.runAsync(() => store.recent()))!, isEmpty);
        expect(find.byType(BoardEditorPage), findsOneWidget);
        await tester.tapAndSettle(
          find.widgetWithText(TextButton, accept ? 'Import' : 'Cancel'),
        );
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(BoardEditorPage), findsOneWidget);
        expect(
          (await tester.runAsync(() => store.recent()))!,
          hasLength(accept ? 1 : 0),
        );
        expect(
          (await tester.runAsync(
            () => File('${store.directory.path}/active.json').readAsString(),
          ))!,
          before,
        );
        expect(find.byType(ReviewPage), findsNothing);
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
