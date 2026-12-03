import 'fixtures/view.dart';
import 'fixtures/pgn_annotations.dart' as pgn_fixture;

import 'fixtures/pump_io.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

const game =
    '[Event "Round trip"]\n[White "A"]\n[Black "B"]\n[Result "*"]\n\n'
    '{Opening note} 1. e4 {my note [%clk 0:05:00]} e5 \$14 (1... c5 {Sicilian}) 2. Nf3 Nc6 3. Bc4 Bc5 *';
final marks = [
  for (var i = 0; i < MoveClassification.values.length; i++)
    ClassifiedMove(ply: i + 1, classification: MoveClassification.values[i]),
];
List<StockfishReview> scores(AnalysisSession session) => [
  for (var i = 0; i < session.positions.length; i++)
    StockfishReview(i * 35 - 70, ''),
];
String annotate(String source) {
  final session = AnalysisSession.fromPgn(source);
  return pgn_fixture.write(
    source,
    scores: scores(session),
    positions: session.positions,
    uciMoves: session.uciMoves,
    classifications: marks
        .where((m) => m.ply <= session.uciMoves.length)
        .toList(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ActiveSessionStore.setTestRepository(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  test('evaluations and all six standard glyphs survive a PGN round trip', () {
    final output = annotate(game);
    final session = AnalysisSession.fromPgn(game);
    final restored = pgn_fixture.read(output);
    expect(
      restored.scores!.map((s) => s.evaluation),
      scores(session).map((s) => s.evaluation),
    );
    expect(
      restored.classifications.map((m) => m.classification),
      MoveClassification.values,
    );
    for (final text in [
      'Opening note',
      'my note',
      '[%clk 0:05:00]',
      'Sicilian',
      r'$14',
    ]) {
      expect(output, contains(text));
    }
    expect(AnalysisSession.fromPgn(output).uciMoves, session.uciMoves);
    expect(annotate(output), output);
  });
  test(
    'reanalyzing replaces scores and quality glyphs without accumulating tags',
    () {
      final first = annotate(game);
      final session = AnalysisSession.fromPgn(first);
      final second = pgn_fixture.write(
        first,
        scores: [
          for (final _ in session.positions) const StockfishReview(123, ''),
        ],
        positions: session.positions,
        uciMoves: session.uciMoves,
        classifications: const [
          ClassifiedMove(ply: 2, classification: MoveClassification.blunder),
        ],
      );
      final restored = pgn_fixture.read(second);
      expect(restored.scores!.every((s) => s.evaluation == 123), isTrue);
      expect(restored.classifications, hasLength(1));
      expect(restored.classifications.single.ply, 2);
      expect(
        RegExp(r'\[%eval').allMatches(second),
        hasLength(session.positions.length),
      );
      expect(second, contains(r'$14'));
    },
  );
  test('analysis-free export retains prose, clocks, variations and positional glyphs', () {
    final output = PgnAnalysisAnnotations.withoutAnalysis(annotate(game));
    expect(output, isNot(contains('[%eval')));
    final pgn = dc.PgnGame.parsePgn(output);
    expect(pgn.moves.mainline().expand((m) => m.nags ?? <int>[]), [14]);
    for (final text in [
      'Opening note',
      'my note',
      '[%clk 0:05:00]',
      'Sicilian',
    ]) {
      expect(output, contains(text));
    }
    expect(
      AnalysisSession.fromPgn(output).uciMoves,
      AnalysisSession.fromPgn(game).uciMoves,
    );
  });
  test(
    'mate-in and terminal mate use White perspective including a Black win',
    () {
      const source = '1. f3 e5 2. g4 Qh4# 0-1';
      final session = AnalysisSession.fromPgn(source);
      final values = [
        const StockfishReview(15, ''),
        const StockfishReview(-50, ''),
        const StockfishReview(-10, ''),
        const StockfishReview(0, '', mate: -1),
        const StockfishReview(0, '', mate: -1),
      ];
      final output = pgn_fixture.write(
        source,
        scores: values,
        positions: session.positions,
        uciMoves: session.uciMoves,
        classifications: const [],
      );
      expect(output, contains('[%eval #-1]'));
      expect(output, contains('[%eval #0]'));
      final restored = pgn_fixture.read(output).scores!;
      expect(restored.last.mate, -1);
      expect(restored[3].mate, -1);
    },
  );
  test('black-to-move setup restores the correct mover for marks', () {
    final fen = dc.kInitialFEN.replaceFirst(' w ', ' b ');
    final source = '[SetUp "1"]\n[FEN "$fen"]\n\n1... e5 2. e4 *';
    final restored = pgn_fixture.read(annotate(source));
    expect(restored.classifications.first.whiteMoved, isFalse);
    expect(restored.classifications[1].whiteMoved, isTrue);
    expect(restored.scores, hasLength(3));
  });
  test(
    'missing or malformed evaluations do not prevent loading move symbols',
    () {
      final source = annotate(game)
          .replaceFirst('[%eval -0.70]', '[%eval bad]');
      final restored = pgn_fixture.read(source);
      expect(restored.scores, isNull);
      expect(restored.classifications, hasLength(6));
      expect(pgn_fixture.read('1. e4 e5 *').scores, isNull);
    },
  );
  test('common eval depths and decimal precision are accepted', () {
    const source = '{[%eval +0.25,18]} 1. e4 {[%eval -0.17, 12]} *';
    expect(pgn_fixture.read(source).scores!.map((s) => s.evaluation), [
      25,
      -17,
    ]);
  });
  test('an unrelated line cannot receive or restore saved annotations', () {
    final other = AnalysisSession.fromPgn('1. d4 d5 *');
    expect(
      () => pgn_fixture.write(
        '1. e4 e5 *',
        scores: scores(other),
        positions: other.positions,
        uciMoves: other.uciMoves,
      ),
      throwsFormatException,
    );
    expect(
      pgn_fixture.read(annotate(game), uciMoves: other.uciMoves).scores,
      isNull,
    );
  });
  test('a played prefix retains its graph beside an unplayed continuation', () {
    const source = '1. e4 e5 2. Nf3 Nc6 *';
    final prefix = AnalysisSession.fromPgn('1. e4 e5 *');
    final output = pgn_fixture.write(
      source,
      scores: scores(prefix),
      positions: prefix.positions,
      uciMoves: prefix.uciMoves,
      classifications: const [],
    );
    expect(
      pgn_fixture.read(output, uciMoves: prefix.uciMoves).scores,
      hasLength(3),
    );
    expect(pgn_fixture.read(output).scores, isNull);
  });
  test('native annotation copy-back keeps exact contexts and is atomic on overflow', () {
    final tree = NativeTree.fromPgn(r"""
[Event "Atomic copy-back"]
[Site "Local"]
[Date "2020.01.02"]
[Round "1"]
[White "Original"]
[Black "Opponent"]
[Result "*"]

{Root note [%eval -0.99]}
1. e4 $6 $14 {Duplicate note [%clk 0:00:10] [%eval -0.10]}
(1. e4 $2 $15 {Selected note [%clk 0:00:07] [%eval -0.50]}
 c5 $6 $16 {Selected reply [%clk 0:00:06] [%eval -0.60]}
 2. Nc3 $5 $17 {Unplayed tail [%clk 0:00:05] [%eval 1.11]})
 e5 {Main reply} 2. Nf3 {Main tail} *
""");
    final root = tree.root;
    final headers = tree.headers;
    final duplicate = root.children.first;
    final mainReply = duplicate.children.single;
    final mainTail = mainReply.children.single;
    final selected = root.children[1];
    final reply = selected.children.single;
    final tail = reply.children.single;
    tree.playedPath = tree.readPath([1, 0])!;
    const lead = [
      dc.PgnComment(text: 'Selected lead', clock: Duration(seconds: 8)),
    ];
    selected.startingComments = lead;
    root.localClockCheckpoint = (
      reading: (whiteMillis: 60001, blackMillis: 60002),
    );
    selected.localClockCheckpoint = (
      reading: (whiteMillis: 45001, blackMillis: 38002),
    );
    reply.localClockCheckpoint = (reading: null);
    tail.localClockCheckpoint = (
      reading: (whiteMillis: 44001, blackMillis: 37002),
    );
    final duplicateNotes = duplicate.comments;
    final tailNotes = tail.comments;
    final contexts = [
      (<int>[], root),
      ([0], duplicate),
      ([0, 0], mainReply),
      ([0, 0, 0], mainTail),
      ([1], selected),
      ([1, 0], reply),
      ([1, 0, 0], tail),
    ];
    void expectUntouchedContext() {
      expect(tree.root, same(root));
      expect(tree.headers, same(headers));
      expect(tree.headers, {
        'Event': 'Atomic copy-back',
        'Site': 'Local',
        'Date': '2020.01.02',
        'Round': '1',
        'White': 'Original',
        'Black': 'Opponent',
        'Result': '*',
      });
      for (final (path, node) in contexts) {
        expect(tree.root.nodeAt(tree.readPath(path)!), same(node));
      }
      expect(tree.writePath(tree.playedPath), [1, 0]);
      expect(tree.playedPath, isNot(root.mainlinePath));
      expect(root.children.map((b) => b.sanMove.san), ['e4', 'e4']);
      expect(mainReply.sanMove.san, 'e5');
      expect(mainTail.sanMove.san, 'Nf3');
      expect(reply.sanMove.san, 'c5');
      expect(tail.sanMove.san, 'Nc3');
      expect(root.localClockCheckpoint, (
        reading: (whiteMillis: 60001, blackMillis: 60002),
      ));
      expect(duplicate.localClockCheckpoint, isNull);
      expect(selected.localClockCheckpoint, (
        reading: (whiteMillis: 45001, blackMillis: 38002),
      ));
      expect(reply.localClockCheckpoint, (reading: null));
      expect(tail.localClockCheckpoint, (
        reading: (whiteMillis: 44001, blackMillis: 37002),
      ));
      expect(selected.startingComments, same(lead));
      expect(selected.startingComments, lead);
      expect(duplicate.comments, same(duplicateNotes));
      expect(duplicate.comments, const [
        dc.PgnComment(
          text: 'Duplicate note',
          clock: Duration(seconds: 10),
          eval: dc.PgnEvaluation.pawns(pawns: -0.10),
        ),
      ]);
      expect(duplicate.nags, [6, 14]);
      expect(mainReply.comments, const [dc.PgnComment(text: 'Main reply')]);
      expect(mainTail.comments, const [dc.PgnComment(text: 'Main tail')]);
      expect(tail.comments, same(tailNotes));
      expect(tail.comments, const [
        dc.PgnComment(
          text: 'Unplayed tail',
          clock: Duration(seconds: 5),
          eval: dc.PgnEvaluation.pawns(pawns: 1.11),
        ),
      ]);
      expect(tail.nags, [5, 17]);
    }

    expectUntouchedContext();
    final session = AnalysisSession.fromTree(tree);
    expect(session.uciMoves, ['e2e4', 'c7c5']);
    PgnAnalysisAnnotations.write(
      tree,
      scores: const [
        StockfishReview(10, ''),
        StockfishReview(25, ''),
        StockfishReview(-75, ''),
      ],
      positions: session.positions,
      uciMoves: session.uciMoves,
      classifications: const [
        ClassifiedMove(ply: 1, classification: MoveClassification.good),
        ClassifiedMove(ply: 2, classification: MoveClassification.blunder),
      ],
    );
    expectUntouchedContext();
    expect(tree.comments, const [
      dc.PgnComment(text: 'Root note'),
      dc.PgnComment(eval: dc.PgnEvaluation.pawns(pawns: 0.10)),
    ]);
    expect(selected.comments, const [
      dc.PgnComment(text: 'Selected note', clock: Duration(seconds: 7)),
      dc.PgnComment(eval: dc.PgnEvaluation.pawns(pawns: 0.25)),
    ]);
    expect(reply.comments, const [
      dc.PgnComment(text: 'Selected reply', clock: Duration(seconds: 6)),
      dc.PgnComment(eval: dc.PgnEvaluation.pawns(pawns: -0.75)),
    ]);
    expect(selected.nags, [15, 1]);
    expect(reply.nags, [16, 4]);

    // Admit the existing tree below the public limit, then make longer scores
    // overflow only after the detached candidate has been annotated.
    final padding =
        AnalysisSession.maxPgnBytes - utf8.encode(tree.export()).length - 1;
    tree.comments = [
      dc.PgnComment(text: 'Root note${'x' * padding}'),
      tree.comments.last,
    ];
    expect(utf8.encode(tree.export()).length, AnalysisSession.maxPgnBytes - 1);
    final committedRootNotes = tree.comments;
    final committedSelectedNotes = selected.comments;
    final committedReplyNotes = reply.comments;
    final committedSelectedNags = selected.nags;
    final committedReplyNags = reply.nags;
    expect(
      () => PgnAnalysisAnnotations.write(
        tree,
        scores: const [
          StockfishReview(1000000, ''),
          StockfishReview(1000000, ''),
          StockfishReview(1000000, ''),
        ],
        positions: session.positions,
        uciMoves: session.uciMoves,
        classifications: const [],
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'failure after detached candidate annotation',
          'Annotated PGN exceeds 5 MB.',
        ),
      ),
    );
    expectUntouchedContext();
    expect(tree.comments, same(committedRootNotes));
    expect(selected.comments, same(committedSelectedNotes));
    expect(reply.comments, same(committedReplyNotes));
    expect(selected.nags, same(committedSelectedNags));
    expect(reply.nags, same(committedReplyNags));
  });
  test('collection export strips each game before applying the combined size limit', () async {
    final annotated = annotate(game);
    final before = Map<String, String>.from({'a': annotated, 'b': annotated});
    final out = await RecentGamesPgn.export(
      ['a', 'b'],
      (id) async => before[id],
      includeAnalysis: false,
    );
    final parsed = await PgnCollection.parse(out);
    expect(parsed.games, hasLength(2));
    expect(out, isNot(contains('[%eval')));
    expect(out, contains('my note'));
    expect(before['a'], annotated);
  });

  testWidgets(
    'completed analysis saves PGN and a fresh Review restores it without a full run',
    (tester) async {
      final session = AnalysisSession.fromPgn(game);
      String? saved;
      var fullCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewPage(
            source: NativeTree.fromPgn(game),
            playerIsWhite: true,
            onHome: () => true,
            evaluator: (fen) async {
              fullCalls++;
              return scores(session)[session.positions.indexOf(fen)];
            },
            maiaEvaluator: (_, _) async => null,
            classifier: ({
              required scores,
              required positions,
              required uciMoves,
            }) async => marks,
            onSessionChanged: (tree, _, _) async => saved = tree.export(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Computer analysis'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('run-computer-analysis')));
      await pumpUntil(
        tester,
        () =>
            saved != null &&
            pgn_fixture.read(saved!).classifications.length == 6,
      );
      final originalSaved = saved!;
      expect(fullCalls, session.positions.length);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      var reopenCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewPage(
            source: NativeTree.fromPgn(originalSaved),
            playerIsWhite: true,
            onSessionChanged: (_, _, _) async {},
            onHome: () => true,
            evaluator: (_) async {
              reopenCalls++;
              return const StockfishReview(0, '');
            },
            maiaEvaluator: (_, _) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('e4!!'), findsOneWidget);
      await tester.tap(find.byTooltip('Computer analysis'));
      await tester.pumpAndSettle();
      final graph = tester.widget<AnalysisGraph>(find.byType(AnalysisGraph));
      expect(graph.scores, hasLength(7));
      expect(graph.classifications, hasLength(6));
      expect(reopenCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'a completed graph survives while move classification is still pending',
    (tester) async {
      final session = AnalysisSession.fromPgn('1. e4 e5 *');
      String? saved;
      final labels = Completer<List<ClassifiedMove>>();
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewPage(
            source: NativeTree.fromPgn(session.pgn),
            playerIsWhite: true,
            onHome: () => true,
            evaluator: (_) async => const StockfishReview(20, ''),
            maiaEvaluator: (_, _) async => null,
            classifier: ({
              required scores,
              required positions,
              required uciMoves,
            }) => labels.future,
            onSessionChanged: (tree, _, _) async => saved = tree.export(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Computer analysis'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('run-computer-analysis')));
      await pumpUntil(
        tester,
        () => saved != null && pgn_fixture.read(saved!).scores != null,
      );
      expect(pgn_fixture.read(saved!).classifications, isEmpty);
      await tester.ensureVisible(
        find.byKey(const ValueKey('cancel-computer-analysis')),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byKey(const ValueKey('cancel-computer-analysis')));
      await tester.pump();
      final before = saved;
      labels.complete(marks.take(2).toList());
      await tester.pumpAndSettle();
      expect(saved, before);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final surface in ['Analysis Board', 'Game review']) {
    testWidgets(
      '$surface saves annotations in the existing record for reopening and export',
      (tester) async {
        final dir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('maia-annotated-storage-'),
        ))!;
        final repo = SessionRepository(dir);
        ActiveSessionStore.setTestRepository(repo);
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          await dir.delete(recursive: true);
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
        const original = '1. f3 e5 2. g4 Qh4# 0-1';
        final session = AnalysisSession.fromPgn(original);
        if (surface == 'Game review') {
          await tester.runAsync(
            () => repo.save({
              'type': 'game',
              'pgn': original,
              'recentState': 'completed',
              'playerIsWhite': true,
              'timePreset': 'unlimited',
              'clockPaused': true,
            }),
          );
          await tester.pumpWidget(const MaiaChessApp());
          await pumpUntil(
            tester,
            () => find
                .widgetWithText(TextButton, 'Analysis Board')
                .evaluate()
                .isNotEmpty,
          );
          await tester.tap(find.widgetWithText(TextButton, 'Analysis Board'));
        } else {
          await tester.pumpWidget(
            MaterialApp(
              home: AnalysisBoardPage(
                initialSession: session,
                maiaElo: 1600,
                evaluator: (_) async => const StockfishReview(0, ''),
                maiaEvaluator: (_, _) async => null,
              ),
            ),
          );
        }
        await pumpUntil(
          tester,
          () => find.byType(ReviewPage).evaluate().isNotEmpty,
        );
        final output = annotate(original);
        final page = tester.widget<ReviewPage>(find.byType(ReviewPage));
        var committed = false;
        final annotatedTree = NativeTree.fromPgn(output);
        final operation = page
            .onSessionChanged(annotatedTree, annotatedTree.playedPath, false)
            .then((_) => committed = true);
        await pumpUntil(tester, () => committed);
        await operation;
        final saved = (await tester.runAsync(
          () => SessionRepository(dir).load(),
        ))!;
        expect((saved['session'] as Map)['pgn'], output);
        if (surface == 'Game review') {
          final activeGame = saved['activeGame'] as Map;
          expect(activeGame['pgn'], contains('[%eval'));
          expect(
            pgn_fixture.read(activeGame['pgn'] as String).classifications,
            isNotEmpty,
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await tester.runAsync(repo.startNew);
          final recent = (await tester.runAsync(
            () => SessionRepository(dir).recent(),
          ))!.single;
          final exported = (await tester.runAsync(
            () => SessionRepository(dir).readPgnForExport(recent.id),
          ))!;
          expect(
            pgn_fixture.read(exported).scores,
            hasLength(session.positions.length),
          );
          expect(pgn_fixture.read(exported).classifications, isNotEmpty);
        } else {
          final restored = AnalysisSession.fromJson(
            Map<String, dynamic>.from(saved['session'] as Map),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await tester.pumpWidget(
            MaterialApp(
              home: AnalysisBoardPage(
                initialSession: restored,
                maiaElo: 1600,
                evaluator: (_) async => const StockfishReview(0, ''),
                maiaEvaluator: (_, _) async => null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Computer analysis'));
          await tester.pumpAndSettle();
          expect(
            tester.widget<AnalysisGraph>(find.byType(AnalysisGraph)).scores,
            hasLength(session.positions.length),
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }

  for (final share in [false, true]) {
    testWidgets(
      '${share ? 'Share' : 'Save'} honors Include analysis without changing the stored PGN',
      (tester) async {
        final pgn = annotate(game);
        String? sent;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == (share ? 'sharePgn' : 'savePgnFile')) {
                sent = (call.arguments as Map)['pgn'] as String;
                return true;
              }
              return null;
            });
        await tester.pumpWidget(
          MaterialApp(
            home: ReviewPage(
              source: NativeTree.fromPgn(pgn),
              playerIsWhite: true,
              onSessionChanged: (_, _, _) async {},
              onHome: () => true,
              evaluator: (_) async => const StockfishReview(0, ''),
              maiaEvaluator: (_, _) async => null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('include-analysis-annotations')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Save PGN file'), findsOneWidget);
        expect(find.text('Share PGN'), findsOneWidget);
        await tester.tap(find.text(share ? 'Share PGN' : 'Save PGN file'));
        await pumpUntil(tester, () => sent != null);
        expect(sent, isNot(contains('[%eval')));
        expect(sent, contains('my note'));
        expect(pgn, contains('[%eval'));
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final share in [false, true]) {
    for (final include in [false, true]) {
      testWidgets(
        'Recent games ${share ? 'Share' : 'Save'} exports both games with analysis=$include',
        (tester) async {
          final source = annotate(game);
          String? sent;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, (call) async {
                if (call.method == (share ? 'sharePgn' : 'savePgnFile')) {
                  sent = (call.arguments as Map)['pgn'] as String;
                  return true;
                }
                return null;
              });
          await tester.pumpWidget(
            MaterialApp(
              home: RecentGamesPage(
                loadGames: () async => [
                  for (final id in ['a', 'b'])
                    RecentSession(id, DateTime.utc(2026, 11, 23), {
                      'type': 'game',
                      'pgn': source,
                    }),
                ],
                readPgnForExport: (_) async => source,
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.longPress(find.byKey(const ValueKey('recent-game-a')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('recent-game-b')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('export-selected-games')));
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile))
                .value,
            isTrue,
          );
          if (!include) {
            await tester.tap(
              find.byKey(const ValueKey('include-analysis-annotations')),
            );
            await tester.pumpAndSettle();
          }
          await tester.tap(find.text(share ? 'Share PGN' : 'Save PGN file'));
          await pumpUntil(tester, () => sent != null);
          final exported = dc.PgnGame.parseMultiGamePgn(sent!);
          expect(exported, hasLength(2));
          expect(sent!.contains('[%eval'), include);
          expect(sent, contains('my note'));
          expect(source, contains('[%eval'));
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }

  testWidgets(
    'failed persistence reports an error without preventing graph display',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ReviewPage(
            source: NativeTree.fromPgn(game),
            playerIsWhite: true,
            onHome: () => true,
            evaluator: (_) async => const StockfishReview(0, ''),
            maiaEvaluator: (_, _) async => null,
            classifier: ({
              required scores,
              required positions,
              required uciMoves,
            }) async => [],
            onSessionChanged: (_, _, _) async =>
                throw const FileSystemException('test write failed'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Computer analysis'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('run-computer-analysis')));
      await pumpUntil(
        tester,
        () => find
            .text('Could not save analysis. The game is unchanged.')
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byType(AnalysisGraph), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('export checkbox fits at 320px/200% ${locale.languageCode}', (
      tester,
    ) async {
      setTestView(tester, const Size(320, 720));
      final strings = await AppLocalizations.delegate.load(locale);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            appBar: AppBar(
              actions: [
                PopupMenuButton<bool>(
                  itemBuilder: (_) => [
                    PgnAnalysisExportOption<bool>(
                      initialValue: true,
                      onChanged: (_) {},
                    ),
                    PopupMenuItem(
                      value: false,
                      child: Text(strings.savePgnFile),
                    ),
                    PopupMenuItem(value: true, child: Text(strings.sharePgn)),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byType(PopupMenuButton<bool>));
      await tester.pumpAndSettle();
      expect(find.text(strings.includeAnalysisAnnotations), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('include-analysis-annotations')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
