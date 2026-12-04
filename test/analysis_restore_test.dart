import 'support/legacy_tree_fixture.dart';

import 'dart:io';
import 'dart:convert';

import 'package:chessground/chessground.dart' as cg;
import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/widget_actions.dart';
import 'fixtures/pump_io.dart';
import 'editor_analysis_navigation_test.dart' show restoreSavedAnalysisStack;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'opening lookup accepts both equivalent en-passant FEN formats',
    () async {
      await OpeningNames.load();
      for (final (move, eco) in [('e4', 'B00'), ('d4', 'A40')]) {
        final game = playSan(dc.Chess.initial, move);
        final canonical = game.fen;
        final fields = canonical.split(' ');
        fields[3] = move == 'e4' ? 'e3' : 'd3';
        final rawEp = fields.join(' ');
        expect(rawEp, isNot(canonical));
        final expected = OpeningNames.identifyPositions([canonical]);
        expect(expected, startsWith(eco));
        expect(OpeningNames.identifyPositions([rawEp]), expected);
        expect(
          OpeningNames.identify([move == 'e4' ? 'e2e4' : 'd2d4']),
          expected,
        );
      }
    },
  );

  Future<void> move(WidgetTester tester, String uci) async {
    tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).onMove!(
      dc.NormalMove.fromUci(uci),
    );
    await tester.pumpAndSettle();
  }

  test(
    'child checkpoints are detached, bounded and tied to the source identity',
    () async {
      final source = <String, dynamic>{
        'schema': 2,
        'type': 'analysis',
        'tree': NativeTree.fromPgn('1. e4 *').toJson(),
        'flipped': false,
        'maiaElo': 1600,
      };
      await ActiveSessionStore.save(source);
      final directory = (await ActiveSessionStore.repository).directory;
      final original = File('${directory.path}/active.json');
      final originalBytes = await original.readAsBytes();
      final stack = await AnalysisChildCheckpoints.create(source);
      final frame = <String, dynamic>{
        'kind': 'analysis',
        'checkpoint': {
          ...source,
          'tree': NativeTree.fromPgn('1. d4 *').toJson(),
        },
      };
      final first = stack.saveFrame(0, frame);
      (frame['checkpoint'] as Map)['flipped'] = true;
      await first;
      expect(
        ((await AnalysisChildCheckpoints.load(source))!
                .frames
                .single['checkpoint']
            as Map)['flipped'],
        false,
      );
      expect(await original.readAsBytes(), originalBytes);
      final unknownBackup = File(
        '${directory.path}/analysis-children/active.json.previous',
      );
      final futureBytes = utf8.encode(
        jsonEncode({'version': 99, 'id': 'future', 'data': {}}),
      );
      await unknownBackup.writeAsBytes(futureBytes);
      final preflight = await AnalysisChildCheckpoints.create(source);
      expect(preflight.hadUnreadable, true);
      final readable = (await AnalysisChildCheckpoints.load(source))!;
      expect(
        readable.hadUnreadable,
        false,
      ); // The same item was already reported.
      expect(readable.frames, hasLength(1));
      expect(await unknownBackup.readAsBytes(), futureBytes);
      for (var index = 1; index < AnalysisChildCheckpoints.maxFrames; index++) {
        await stack.saveFrame(index, frame);
      }
      final auxiliary = File('${directory.path}/analysis-children/active.json');
      final full = await auxiliary.readAsBytes();
      await expectLater(
        Future.sync(
          () => stack.saveFrame(AnalysisChildCheckpoints.maxFrames, frame),
        ),
        throwsFormatException,
      );
      await expectLater(
        Future.sync(
          () => stack.saveFrame(0, {
            ...frame,
            'padding': 'x' * AnalysisChildCheckpoints.maxBytes,
          }),
        ),
        throwsFormatException,
      );
      expect(await auxiliary.readAsBytes(), full);
      await stack.saveFrame(0, frame);
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(AnalysisChildCheckpoints.maxFrames),
      );
      await stack.saveFrame(1, frame, discardDescendants: true);
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(2),
      );
      await stack.truncate(1);
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(1),
      );
      final repository = await ActiveSessionStore.repository;
      final ownerA = jsonDecode(await original.readAsString()) as Map;
      final restoreA = await repository.preserveCheckpoint();
      await ActiveSessionStore.save({'type': 'game', 'pgn': '1. e4 *'});
      expect(
        (jsonDecode(await original.readAsString()) as Map).containsKey(
          'analysisVisit',
        ),
        false,
      );
      await restoreA();
      expect(
        (jsonDecode(await original.readAsString()) as Map)['analysisVisit'],
        ownerA['analysisVisit'],
      );
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(1),
      );
      final blockedDelete = Directory('${auxiliary.path}.pending');
      await blockedDelete.create();
      await expectLater(stack.truncate(0), throwsA(isA<FileSystemException>()));
      await blockedDelete.delete();
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(1),
      );
      await ActiveSessionStore.save(source, newAnalysisVisit: true);
      final ownerB = jsonDecode(await original.readAsString()) as Map;
      expect(ownerB['id'], ownerA['id']);
      expect(ownerB['analysisVisit'], isNot(ownerA['analysisVisit']));
      expect(await AnalysisChildCheckpoints.load(source), isNull);
      await expectLater(stack.saveFrame(0, frame), throwsFormatException);
      final newerVisit = await AnalysisChildCheckpoints.create(source);
      await newerVisit.saveFrame(0, frame);
      await stack.truncate(0); // Same game ID does not authorize an old Back.
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(1),
      );
      await ActiveSessionStore.startNew();
      await ActiveSessionStore.save(
        source,
      ); // Same chess data, different source identity.
      expect(await AnalysisChildCheckpoints.load(source), isNull);
      await expectLater(stack.saveFrame(0, frame), throwsFormatException);
      final replacement = await AnalysisChildCheckpoints.create(source);
      await replacement.saveFrame(0, frame);
      await stack.truncate(0); // A late old owner cannot delete the new chain.
      expect(
        (await AnalysisChildCheckpoints.load(source))!.frames,
        hasLength(1),
      );
      await replacement.truncate(0);
      expect(await AnalysisChildCheckpoints.load(source), isNull);
      final legacyOwner = (jsonDecode(await original.readAsString()) as Map)
        ..remove('analysisVisit');
      await original.writeAsString(jsonEncode(legacyOwner));
      final legacyBytes = await original.readAsBytes();
      expect(await AnalysisChildCheckpoints.load(source), isNull);
      expect(await original.readAsBytes(), legacyBytes);
      await AnalysisChildCheckpoints.create(source);
      final admitted = jsonDecode(await original.readAsString()) as Map;
      expect(admitted['analysisVisit'], isA<String>());
      expect(admitted['data'], legacyOwner['data']);
    },
  );

  testWidgets(
    'an unreadable child chain reports the problem and keeps its source usable',
    (tester) async {
      final tree = NativeTree.fromPgn('1. e4 {Original} *');
      final source = <String, Object?>{
        'schema': 2,
        'type': 'analysis',
        'tree': tree.toJson(),
        'currentPath': [0],
        'currentFen': tree.root.nodeAt(tree.playedPath).position.fen,
        'maiaElo': 1600,
      };
      await ActiveSessionStore.save(source);
      final repository = await ActiveSessionStore.repository;
      final mainFile = File('${repository.directory.path}/active.json');
      final mainBytes = await mainFile.readAsBytes();
      final auxiliary = File(
        '${repository.directory.path}/analysis-children/active.json',
      );
      final children = await AnalysisChildCheckpoints.create(source);
      await children.saveFrame(0, {'kind': 'analysis', 'checkpoint': source});
      final previous = File('${auxiliary.path}.previous');
      final oldBytes = await auxiliary.readAsBytes();
      await previous.writeAsBytes(oldBytes);
      await auxiliary.writeAsString(
        jsonEncode({'version': 99, 'id': 'future-child', 'data': {}}),
      );
      await restoreSavedAnalysisStack(tester, depth: 1);
      await pumpUntil(
        tester,
        () => find
            .text(
              'Some saved analysis could not be restored. Your original game or analysis is unchanged.',
            )
            .evaluate()
            .isNotEmpty,
      );
      expect(
        tester.widget<ReviewPage>(find.byType(ReviewPage)).source.export(),
        tree.export(),
      );
      expect(await mainFile.readAsBytes(), mainBytes);
      await tester.drag(find.byType(SnackBar), const Offset(0, 120));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(
        find.byKey(const ValueKey('previous-move-button')),
      );
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).controller.fen,
        tree.root.position.fen,
      );
      await tester.tapAndSettle(find.byKey(const ValueKey('next-move-button')));
      expect(
        tester.widget<cg.Chessboard>(find.byType(cg.Chessboard)).controller.fen,
        tree.root.nodeAt(tree.playedPath).position.fen,
      );
      expect((await ActiveSessionStore.load())!['tree'], tree.toJson());
      expect(jsonDecode(await auxiliary.readAsString())['version'], 99);
      expect(await previous.readAsBytes(), oldBytes);
      expect(tester.takeException(), isNull);
      await tester.pumpWidgetAndSettle(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a played pawn variation restores its selected position and orientation',
    (tester) async {
      await tester.pumpWidgetAndSettle(
        MaterialApp(
          home: AnalysisBoardPage(
            initialSession: AnalysisSession.start(),
            maiaElo: 1600,
            evaluator: (_) async => const StockfishReview(0, 'e2e4'),
            maiaEvaluator: (_, _) async => null,
          ),
        ),
      );
      await move(tester, 'e2e4');
      await move(tester, 'e7e5');
      await tester.tapAndSettle(
        find.byKey(const ValueKey('previous-move-button')),
      );
      await tester.tapAndSettle(
        find.byKey(const ValueKey('previous-move-button')),
      );
      await move(tester, 'd2d4');
      await tester.tapAndSettle(find.byTooltip('Flip board'));
      final saved = (await ActiveSessionStore.load())!;
      // Legacy saved positions can omit a non-capturable en-passant square.
      saved['currentFen'] = dc.Chess.fromSetup(
        dc.Setup.parseFen(saved['currentFen'] as String),
      ).fen;
      await tester.pumpWidgetAndSettle(const SizedBox.shrink());
      await tester.pumpWidgetAndSettle(
        MaterialApp(
          home: AnalysisBoardPage(
            initialSession: AnalysisSession.fromTree(
              NativeTree.fromJson(saved['tree'] as Map),
            ),
            initialTree: NativeTree.fromJson(saved['tree'] as Map),

            initialCurrentFen: saved['currentFen'] as String,
            initialFlipped: saved['flipped'] as bool,
            maiaElo: 1600,
            evaluator: (_) async => const StockfishReview(0, 'd7d5'),
            maiaEvaluator: (_, _) async => null,
          ),
        ),
      );
      final board = tester.widget<cg.Chessboard>(find.byType(cg.Chessboard));
      expect(board.controller.lastMove?.uci, 'd2d4');
      expect(board.orientation, dc.Side.black);
      expect(find.text('e4'), findsOneWidget);
      expect(find.text('e5'), findsOneWidget);
      expect(find.text('d4'), findsOneWidget);
    },
  );

  for (final legacy in [false, true]) {
    testWidgets(
      'playing an existing reply retains its continuation and comments (legacy=$legacy)',
      (tester) async {
        final session = AnalysisSession.fromPgn(
          '1. e4 e5 (1... c5 {Keep this note} 2. Nf3) *',
        );
        final json = TreeFixture.parseTree(session.pgn).single.toJson();
        final child = (json['children'] as List).single as Map;
        child['baseFen'] = dc.Chess.fromSetup(
          dc.Setup.parseFen(child['baseFen'] as String),
        ).fen;
        await tester.pumpWidgetAndSettle(
          MaterialApp(
            home: AnalysisBoardPage(
              initialSession: session,
              initialCurrentFen: session.positions[1],
              initialTree: TreeFixture.native(
                session.pgn,
                legacy ? [LegacyVariation.fromJson(json)] : const [],
              ),

              maiaElo: 1600,
              evaluator: (_) async => const StockfishReview(0, 'c7c5'),
              maiaEvaluator: (_, _) async => null,
            ),
          ),
        );
        await move(tester, 'c7c5');
        final saved = (await ActiveSessionStore.load())!;
        final lines = fixtureJson(saved)
            .map(
              (v) =>
                  LegacyVariation.fromJson(Map<String, dynamic>.from(v as Map)),
            )
            .toList();
        final exported = TreeFixture.export(session.pgn, const [], lines);
        expect(exported, contains('Nf3'));
        expect(exported, contains('Keep this note'));
        final root = lines.single;
        expect(root.children.single.sanMoves, ['c5', 'Nf3']);
        expect(
          dc.Chess.fromSetup(dc.Setup.parseFen(saved['currentFen'] as String))
              .turn,
          dc.Side.white,
        );
      },
    );
  }
}
