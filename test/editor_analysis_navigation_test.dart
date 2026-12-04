import 'dart:typed_data';
import 'dart:io';

import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/pump_io.dart';

class _CannotClearAnalysis extends SessionRepository {
  _CannotClearAnalysis()
    : super.forTesting(
        Directory('/maia-widget-session-storage/analysis-clear-failure'),
      );
  @override
  Future<void> startNew({DateTime? gameStartedAt}) async {
    throw const FileSystemException('Test checkpoint clear failure');
  }
}

Future<void> restoreSavedAnalysisStack(
  WidgetTester tester, {
  int depth = 2,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  await tester.pumpWidget(
    MaterialApp(
      home: GamePage(
        maiaEvaluator: (_, _) async => Float32List(4352),
        reviewEvaluator: (_) async => const StockfishReview(0, ''),
      ),
    ),
  );
  await pumpUntil(
    tester,
    () =>
        find.byType(AnalysisBoardPage, skipOffstage: false).evaluate().length ==
        depth,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openEditor(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Board Editor'));
    await tester.pumpAndSettle();
  }

  for (final flipped in [false, true]) {
    for (final back in ['system', 'toolbar']) {
      testWidgets(
        'editor analysis retains the draft and source tree ($flipped/$back)',
        (tester) async {
          final session = AnalysisSession.fromPgn(
            '1. e4 e5 (1... c5 {Keep this note} 2. Nf3) 2. Nf3 Nc6 *',
          );
          await tester.pumpWidget(
            MaterialApp(
              navigatorObservers: [maiaRouteObserver],
              home: AnalysisBoardPage(
                initialSession: session,
                initialCurrentFen: session.positions[1],
                initialFlipped: flipped,
                maiaElo: 1600,
                secondMaiaElo: 2200,
                useMoveHistory: true,
                gameAnalysisQuality: GameAnalysisQuality.fast,
                evaluator: (_) async => const StockfishReview(0, ''),
                maiaEvaluator: (_, _) async => null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
            dc.NormalMove.fromUci('c7c5'),
          );
          await tester.pumpAndSettle();
          final sourceState = tester.state(find.byType(ReviewPage));
          final before = await ActiveSessionStore.load();
          expect((before!['tree'] as Map)['pgn'], contains('Keep this note'));

          await openEditor(tester);
          var editor = tester.widget<cg.ChessboardEditor>(
            find.byType(cg.ChessboardEditor),
          );
          expect(editor.orientation, flipped ? dc.Side.black : dc.Side.white);
          await tester.tap(find.byKey(const ValueKey('board-editor-flip')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('editor-knight-white')));
          await tester.pumpAndSettle();
          editor = tester.widget<cg.ChessboardEditor>(
            find.byType(cg.ChessboardEditor),
          );
          // Edit by the real board's square gesture, retaining the selected tool.
          final white = editor.orientation == dc.Side.white;
          for (final square in [dc.Square.b1, dc.Square.a3]) {
            await tester.tapAt(
              tester.getTopLeft(find.byType(cg.ChessboardEditor)) +
                  Offset(
                    (white ? square.file + .5 : 7.5 - square.file) *
                        editor.size /
                        8,
                    (white ? 7.5 - square.rank : square.rank + .5) *
                        editor.size /
                        8,
                  ),
            );
            await tester.pumpAndSettle();
          }
          await tester.pumpAndSettle();
          editor = tester.widget<cg.ChessboardEditor>(
            find.byType(cg.ChessboardEditor),
          );
          final draft = cg.writeFen(editor.pieces);
          final editorState = tester.state(find.byType(BoardEditorPage));
          await tester.tap(find.byKey(const ValueKey('editor-analyze')));
          await tester.pumpAndSettle();
          final child = tester.widget<AnalysisBoardPage>(
            find.byType(AnalysisBoardPage),
          );
          expect(child.initialSession.positions.single.split(' ').first, draft);
          expect(child.initialFlipped, !flipped);
          expect(child.maiaElo, 1600);
          expect(child.secondMaiaElo, 2200);
          expect(child.useMoveHistory, isTrue);
          tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
            dc.NormalMove.fromUci('g1f3'),
          );
          await tester.pumpAndSettle();
          expect(await ActiveSessionStore.load(), before);
          expect(
            find.byType(BoardEditorPage, skipOffstage: false),
            findsOneWidget,
          );
          expect(
            find.byType(AnalysisBoardPage, skipOffstage: false),
            findsNWidgets(2),
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
          await tester.pumpAndSettle();
          if (back == 'system') {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.byTooltip('Back'));
          }
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(BoardEditorPage)), same(editorState));
          editor = tester.widget<cg.ChessboardEditor>(
            find.byType(cg.ChessboardEditor),
          );
          expect(cg.writeFen(editor.pieces), draft);
          expect(editor.orientation, flipped ? dc.Side.white : dc.Side.black);
          expect(await ActiveSessionStore.load(), before);
          // The same draft can be analyzed repeatedly without replacing its source.
          await tester.tap(find.byKey(const ValueKey('editor-analyze')));
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(tester.state(find.byType(ReviewPage)), same(sourceState));
          expect(await ActiveSessionStore.load(), before);
          expect(
            tester
                .widget<cg.Chessboard>(find.byType(cg.Chessboard))
                .orientation,
            flipped ? dc.Side.black : dc.Side.white,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }

  testWidgets(
    'a restart restores both Analysis trees and the editor Back route',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AnalysisBoardPage(
            initialSession: AnalysisSession.fromPgn(
              '1. e4 {Source} e5 (1... c5 {Alternative}) *',
            ),
            maiaElo: 1600,
            evaluator: (_) async => const StockfishReview(0, ''),
            maiaEvaluator: (_, _) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = await ActiveSessionStore.load();
      await openEditor(tester);
      await tester.tap(find.byKey(const ValueKey('editor-knight-white')));
      await tester.pumpAndSettle();
      tester
          .widget<cg.ChessboardEditor>(find.byType(cg.ChessboardEditor))
          .onDroppedPiece!(
        dc.Square.b1,
        dc.Square.a3,
        const dc.Piece(color: dc.Side.white, role: dc.Role.knight),
      );
      await tester.pumpAndSettle();
      final draft = cg.writeFen(
        tester
            .widget<cg.ChessboardEditor>(find.byType(cg.ChessboardEditor))
            .pieces,
      );
      await tester.tap(find.byKey(const ValueKey('editor-analyze')));
      await tester.pumpAndSettle();
      tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
        dc.NormalMove.fromUci('g1f3'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('analysis-flip-button')));
      await tester.pumpAndSettle();
      final children = (await AnalysisChildCheckpoints.load(before!))!;
      expect(children.frames.map((frame) => frame['kind']), [
        'editor',
        'analysis',
      ]);
      final child = children.frames.last['checkpoint'] as Map;
      expect((child['tree'] as Map)['pgn'], contains('Nf3'));
      await openEditor(tester);
      await tester.tap(find.byKey(const ValueKey('editor-analyze')));
      await tester.pumpAndSettle();
      tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
        dc.NormalMove.fromUci('g8f6'),
      );
      await tester.pumpAndSettle();
      final grandchild =
          (await AnalysisChildCheckpoints.load(before))!
                  .frames
                  .last['checkpoint']
              as Map;
      final repository = await ActiveSessionStore.repository;
      final auxiliary = File(
        '${repository.directory.path}/analysis-children/active.json',
      );
      final auxiliaryBytes = await auxiliary.readAsBytes();
      final unknownBackup = File('${auxiliary.path}.previous');
      final unknownBytes = '{"version":99}'.codeUnits;
      await unknownBackup.writeAsBytes(unknownBytes);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(await ActiveSessionStore.load(), before);
      await restoreSavedAnalysisStack(tester, depth: 3);
      expect(await auxiliary.readAsBytes(), auxiliaryBytes);
      expect(await unknownBackup.readAsBytes(), unknownBytes);
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).controller.fen,
        grandchild['currentFen'],
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BoardEditorPage), findsOneWidget);
      await pumpUntil(
        tester,
        () =>
            tester
                .widget<IconButton>(
                  find.byKey(const ValueKey('board-editor-flip')),
                )
                .onPressed !=
            null,
      );
      if (find.byType(SnackBar).hitTestable().evaluate().isNotEmpty) {
        await tester.drag(
          find.byType(SnackBar).hitTestable().last,
          const Offset(0, 120),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const ValueKey('board-editor-flip')));
      await tester.pumpAndSettle();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      final paused = await pumpIo(
        tester,
        () => AnalysisChildCheckpoints.load(before),
      );
      expect(paused!.frames.last['flipped'], false);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await restoreSavedAnalysisStack(tester);
      await pumpUntil(
        tester,
        () => find.byType(BoardEditorPage).evaluate().isNotEmpty,
      );
      expect(
        tester
            .widget<cg.ChessboardEditor>(find.byType(cg.ChessboardEditor))
            .orientation,
        dc.Side.white,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).controller.fen,
        child['currentFen'],
      );
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).orientation,
        dc.Side.black,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BoardEditorPage), findsOneWidget);
      final editor = tester.widget<cg.ChessboardEditor>(
        find.byType(cg.ChessboardEditor),
      );
      expect(cg.writeFen(editor.pieces), draft);
      expect(editor.pointerMode, cg.EditorPointerMode.edit);
      expect(
        (await AnalysisChildCheckpoints.load(before))!.frames
            .map((frame) => frame['kind']),
        ['editor'],
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(await AnalysisChildCheckpoints.load(before), isNull);
      expect((await ActiveSessionStore.load())!['tree'], before['tree']);
      expect(find.text('Alternative'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final (system, failClear) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    testWidgets(
      'root Analysis exits (system=$system, clearFailure=$failClear)',
      (tester) async {
        if (failClear) {
          ActiveSessionStore.setTestRepository(_CannotClearAnalysis());
          addTearDown(() => ActiveSessionStore.setTestRepository(null));
        }
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AnalysisBoardPage(
                        initialSession: AnalysisSession.fromPgn('1. e4 *'),
                        maiaElo: 1600,
                        evaluator: (_) async => const StockfishReview(0, ''),
                        maiaEvaluator: (_, _) async => null,
                      ),
                    ),
                  ),
                  child: const Text('Open analysis'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open analysis'));
        await tester.pumpAndSettle();
        final before = await ActiveSessionStore.load();
        expect(before, isNotNull);
        if (system) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.byTooltip('Home'));
        }
        await tester.pumpAndSettle();
        expect(find.text('Open analysis'), findsOneWidget);
        expect(await ActiveSessionStore.load(), failClear ? before : isNull);
        if (failClear) {
          expect(
            find.text('Could not save analysis. The game is unchanged.'),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('leaving the entire nested stack keeps the Home tombstone', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [maiaRouteObserver],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => AnalysisBoardPage(
                  initialSession: AnalysisSession.start(),
                  maiaElo: 1600,
                  evaluator: (_) async => const StockfishReview(0, ''),
                  maiaEvaluator: (_, _) async => null,
                ),
              ),
            ),
            child: const Text('Open analysis'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open analysis'));
    await tester.pumpAndSettle();
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('editor-analyze')));
    await tester.pumpAndSettle();
    await ActiveSessionStore.clear();
    navigator.currentState!.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(find.text('Open analysis'), findsOneWidget);
    expect(await ActiveSessionStore.load(), isNull);
    expect(tester.takeException(), isNull);
  });
}
