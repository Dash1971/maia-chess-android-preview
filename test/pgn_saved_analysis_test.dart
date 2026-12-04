import 'fixtures/widget_actions.dart';
import 'fixtures/review_contract.dart';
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

class _HeldReviewCheckpoint extends SessionRepository {
  _HeldReviewCheckpoint(super.directory);
  bool holdNext = false;
  bool failRestore = false;
  int restoreFailures = 0;
  int restores = 0;
  final captured = Completer<void>();
  final release = Completer<void>();

  @override
  Future<Future<void> Function()> preserveCheckpoint() async {
    final restore = await super.preserveCheckpoint();
    if (holdNext) {
      holdNext = false;
      captured.complete();
      await release.future;
    }
    return () async {
      if (failRestore) {
        restoreFailures++;
        throw const FileSystemException('Held restore failure');
      }
      await restore();
      restores++;
    };
  }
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
    tree.playedPath = tree.readPath([1, 0])!;
    tree.root.children[1].startingComments = const [
      dc.PgnComment(text: 'Selected lead', clock: Duration(seconds: 8)),
    ];
    final clockPaths = <List<int>>[
      [],
      [0],
      [1],
      [1, 0],
      [1, 0, 0],
    ];
    const checkpoints = [
      (reading: (whiteMillis: 60001, blackMillis: 60002)),
      null,
      (reading: (whiteMillis: 45001, blackMillis: 38002)),
      (reading: null),
      (reading: (whiteMillis: 44001, blackMillis: 37002)),
    ];
    for (var i = 0; i < clockPaths.length; i++) {
      tree.root.nodeAt(tree.readPath(clockPaths[i])!).localClockCheckpoint =
          checkpoints[i];
    }
    final headers = Map<String, String>.from(tree.headers);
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
    final expected = NativeTree.fromPgn(r"""
{Root note} {[%eval 0.10]}
1. e4 $6 $14 {Duplicate note [%clk 0:00:10] [%eval -0.10]}
({Selected lead [%clk 0:00:08]} 1. e4 $15 $1
 {Selected note [%clk 0:00:07]} {[%eval 0.25]}
 c5 $16 $4 {Selected reply [%clk 0:00:06]} {[%eval -0.75]}
 2. Nc3 $5 $17 {Unplayed tail [%clk 0:00:05] [%eval 1.11]})
 e5 {Main reply} 2. Nf3 {Main tail} *
""");
    expected.headers
      ..clear()
      ..addAll(headers);
    expected.playedPath = expected.readPath([1, 0])!;
    expect(tree.toJson(), expected.toJson());
    expect([
      for (final path in clockPaths)
        tree.root.nodeAt(tree.readPath(path)!).localClockCheckpoint,
    ], checkpoints);

    // The source is admissible; only the newly annotated candidate overflows.
    final padding =
        AnalysisSession.maxPgnBytes - utf8.encode(tree.export()).length - 1;
    tree.comments = [
      dc.PgnComment(text: 'Root note${'x' * padding}'),
      tree.comments.last,
    ];
    expect(utf8.encode(tree.export()).length, AnalysisSession.maxPgnBytes - 1);
    final committed = tree.toJson();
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
    expect(tree.toJson(), committed);
    expect([
      for (final path in clockPaths)
        tree.root.nodeAt(tree.readPath(path)!).localClockCheckpoint,
    ], checkpoints);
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

  for (final (exit, failedSave, homeOutcome) in <(String?, bool, String)>[
    for (final exit in <String?>[null, 'Back', 'Home', 'system Back'])
      (exit, false, 'success'),
    ('Back', true, 'success'),
    ('system Back', true, 'success'),
    ('Home', true, 'canceled'),
    ('Home', true, 'error'),
  ]) {
    testWidgets(
      'completed analysis position action: exit=$exit saveFailure=$failedSave Home=$homeOutcome',
      (tester) async {
        final dir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('review-deferred-save-'),
        ))!;
        final repo = _HeldReviewCheckpoint(dir);
        ActiveSessionStore.setTestRepository(repo);
        addTearDown(() => dir.delete(recursive: true));
        final session = AnalysisSession.fromPgn(game);
        final labels = Completer<List<ClassifiedMove>>();
        String? saved;
        var fullCalls = 0;
        var homeCalls = 0;
        var failAnnotationWrite = false;
        var annotationFailures = 0;
        Map<String, dynamic>? sourceCheckpoint;
        final page = ReviewPage(
          source: NativeTree.fromPgn(game),
          playerIsWhite: true,
          returnToPrevious: exit == 'Back',
          onHome: () async {
            homeCalls++;
            if (failedSave && homeCalls == 1) {
              expect(await repo.load(), sourceCheckpoint);
              if (homeOutcome == 'error') {
                throw const FileSystemException('Home archive failure');
              }
              if (homeOutcome == 'canceled') return false;
            }
            expect(pgn_fixture.read(saved!).classifications, hasLength(6));
            expect(
              pgn_fixture
                  .read(((await repo.load())!['tree'] as Map)['pgn'] as String)
                  .classifications,
              hasLength(6),
            );
            return true;
          },
          evaluator: (fen) async {
            fullCalls++;
            return scores(session)[session.positions.indexOf(fen)];
          },
          maiaEvaluator: (_, _) async => null,
          classifier: ({
            required scores,
            required positions,
            required uciMoves,
          }) => labels.future,
          onSessionChanged: (tree, _, _) async {
            saved = tree.export();
            if (failAnnotationWrite) {
              annotationFailures++;
              throw const FileSystemException('Annotation write failure');
            }
            await repo.save({
              'schema': 2,
              'type': 'analysis',
              'session': {'pgn': saved},
              'tree': tree.toJson(),
            });
          },
        );
        await reviewPump(
          tester,
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(context)
                          .push<void>(MaterialPageRoute(builder: (_) => page)),
                  child: const Text('Open Review'),
                ),
              ),
            ),
          ),
        );
        await reviewTap(tester, find.text('Open Review'));
        await reviewTap(tester, find.byTooltip('Computer analysis'));
        await tester.tap(find.byKey(const ValueKey('run-computer-analysis')));
        await pumpUntil(
          tester,
          () => saved != null && pgn_fixture.read(saved!).scores != null,
        );
        sourceCheckpoint = await pumpIo(tester, repo.load);
        repo.holdNext = true;
        await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Board Editor'));
        await pumpUntil(tester, () => repo.captured.isCompleted);
        failAnnotationWrite = failedSave;
        labels.complete(marks);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<AnalysisGraph>(find.byType(AnalysisGraph))
              .classifications,
          hasLength(6),
        );
        repo.release.complete();
        await pumpUntil(
          tester,
          () => find.byType(BoardEditorPage).evaluate().isNotEmpty,
        );
        repo.failRestore = exit != null && !failedSave;
        await reviewTap(
          tester,
          find.descendant(
            of: find.byType(BoardEditorPage),
            matching: find.byTooltip('Back'),
          ),
        );
        Future<void> leave() async {
          if (exit == 'system Back') {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
          } else {
            await reviewTap(
              tester,
              find.descendant(
                of: find.byType(ReviewPage),
                matching: find.byTooltip(exit!),
              ),
            );
          }
        }

        if (exit != null && !failedSave) {
          await pumpUntil(tester, () => repo.restoreFailures == 1);
          expect(find.byType(BoardEditorPage), findsNothing);
          final reviewContext = tester.element(find.byType(ReviewPage));
          expect(ModalRoute.of(reviewContext)!.isCurrent, isTrue);
          expect(
            tester
                .widget<IconButton>(
                  find.byKey(const ValueKey('analysis-actions-menu')),
                )
                .onPressed,
            isNotNull,
          );
          final beforeExit = await pumpIo(tester, repo.load);
          expect(
            pgn_fixture
                .read((beforeExit!['tree'] as Map)['pgn'] as String)
                .classifications,
            isEmpty,
          );

          // Every existing exit must retry restoration before touching the
          // source owner. A repeated failure leaves Review and storage intact.
          await leave();
          await pumpUntil(tester, () => repo.restoreFailures == 2);
          expect(find.byType(ReviewPage), findsOneWidget);
          expect(await pumpIo(tester, repo.load), beforeExit);
          expect(homeCalls, 0);
          repo.failRestore = false;
          await leave();
          await pumpUntil(
            tester,
            () => find.byType(ReviewPage).evaluate().isEmpty,
          );
          expect(homeCalls, exit == 'Home' ? 1 : 0);
        }
        if (failedSave) {
          await pumpUntil(tester, () => annotationFailures > 0);
          expect(repo.restores, greaterThan(0));
          expect(await pumpIo(tester, repo.load), sourceCheckpoint);
          expect(
            find.text('Could not save analysis. The game is unchanged.'),
            findsWidgets,
          );
          await leave();
          if (exit == 'Home') {
            await pumpUntil(tester, () => homeCalls == 1);
            expect(find.byType(ReviewPage), findsOneWidget);
            expect(await pumpIo(tester, repo.load), sourceCheckpoint);
            failAnnotationWrite = false;
            await leave();
          }
          await pumpUntil(
            tester,
            () => find.byType(ReviewPage).evaluate().isEmpty,
          );
          expect(homeCalls, exit == 'Home' ? 2 : 0);
        }
        await pumpIo(tester, repo.load);
        expect(pgn_fixture.read(saved!).classifications, hasLength(6));
        final persisted = (await pumpIo(tester, repo.load))!;
        final originalSaved = (persisted['tree'] as Map)['pgn'] as String;
        final retainedMarks = failedSave && exit != 'Home' ? 0 : 6;
        expect(
          pgn_fixture.read(originalSaved).classifications,
          hasLength(retainedMarks),
        );
        expect(fullCalls, session.positions.length);
        await reviewPump(tester, const SizedBox.shrink());
        var reopenCalls = 0;
        await reviewPump(
          tester,
          reviewContract(
            source: NativeTree.fromPgn(originalSaved),
            evaluator: (_) async {
              reopenCalls++;
              return const StockfishReview(0, '');
            },
            maiaEvaluator: (_, _) async => null,
          ),
        );
        expect(
          find.textContaining('e4!!'),
          retainedMarks == 0 ? findsNothing : findsOneWidget,
        );
        await reviewTap(tester, find.byTooltip('Computer analysis'));
        final graph = tester.widget<AnalysisGraph>(find.byType(AnalysisGraph));
        expect(graph.scores, hasLength(7));
        expect(graph.classifications, hasLength(retainedMarks));
        expect(reopenCalls, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final stop in [true, false]) {
    testWidgets('incomplete rerun retains the complete graph (Stop=$stop)', (
      tester,
    ) async {
      final pending = Completer<StockfishReview>();
      var hold = false;
      await reviewPump(
        tester,
        reviewContract(
          source: NativeTree.fromPgn(annotate(game)),
          evaluator: (_) => hold
              ? pending.future
              : Future.value(const StockfishReview(900, '')),
          maiaEvaluator: (_, _) async => null,
        ),
      );
      await reviewTap(tester, find.byTooltip('Computer analysis'));
      final before = tester
          .widget<AnalysisGraph>(find.byType(AnalysisGraph))
          .scores
          .map((s) => s.evaluation)
          .toList();
      hold = true;
      await tester.ensureVisible(find.text('Run computer analysis'));
      await reviewTap(tester, find.text('Run computer analysis'));
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .scores
            .map((s) => s.evaluation),
        before,
      );
      final interrupt = find.byKey(
        ValueKey(stop ? 'cancel-computer-analysis' : 'analysis-engine-toggle'),
      );
      await tester.ensureVisible(interrupt);
      await reviewTap(tester, interrupt);
      pending.complete(const StockfishReview(1234, ''));
      await tester.pumpAndSettle();
      if (!stop) {
        await reviewTap(
          tester,
          find.byKey(const ValueKey('analysis-engine-toggle')),
        );
        await reviewTap(tester, find.byTooltip('Computer analysis'));
      }
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .scores
            .map((s) => s.evaluation),
        before,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'old move markings survive Classifying and Stop until a completed replacement',
    (tester) async {
      String? saved;
      final jobs = List.generate(3, (_) => Completer<List<ClassifiedMove>>());
      var runs = 0;
      await reviewPump(
        tester,
        reviewContract(
          source: NativeTree.fromPgn(annotate(game)),
          evaluator: (_) async => const StockfishReview(123, ''),
          maiaEvaluator: (_, _) async => null,
          classifier: ({
            required scores,
            required positions,
            required uciMoves,
          }) => jobs[runs++].future,
          onSessionChanged: (tree, _, _) async => saved = tree.export(),
        ),
      );
      await reviewTap(tester, find.byTooltip('Computer analysis'));
      Future<void> start(int count) async {
        final run = find.text(
          l10n(tester.element(find.byType(ReviewPage))).runAnalysis,
        );
        await tester.ensureVisible(run);
        await tester.tap(run);
        await pumpUntil(tester, () => runs == count);
        await tester.pump();
      }

      await start(1);
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .scores
            .first
            .evaluation,
        123,
      );
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .classifications,
        hasLength(6),
      );
      expect(pgn_fixture.read(saved!).classifications, hasLength(6));
      final stop = find.byKey(const ValueKey('cancel-computer-analysis'));
      await tester.ensureVisible(stop);
      await reviewTap(tester, stop);
      final stopped = saved;
      jobs[0].complete(const [
        ClassifiedMove(ply: 1, classification: MoveClassification.blunder),
      ]);
      await tester.pumpAndSettle();
      expect(saved, stopped);
      expect(pgn_fixture.read(saved!).classifications, hasLength(6));
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .classifications,
        hasLength(6),
      );
      await start(2);
      jobs[1].complete(const [
        ClassifiedMove(ply: 1, classification: MoveClassification.blunder),
      ]);
      await tester.pumpAndSettle();
      expect(
        pgn_fixture.read(saved!).classifications.single.classification,
        MoveClassification.blunder,
      );
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .classifications,
        hasLength(1),
      );
      await start(3);
      jobs[2].complete(const []);
      await tester.pumpAndSettle();
      expect(pgn_fixture.read(saved!).classifications, isEmpty);
      expect(
        tester
            .widget<AnalysisGraph>(find.byType(AnalysisGraph))
            .classifications,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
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
          await tester.openRecentGame();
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
        expect((saved['tree'] as Map)['pgn'], output);
        expect(saved.containsKey('session'), isFalse);
        if (surface == 'Game review') {
          final activeGame = saved['activeGame'] as Map;
          expect(activeGame['pgn'], contains('[%eval'));
          expect(
            pgn_fixture.read(activeGame['pgn'] as String).classifications,
            isNotEmpty,
          );
          await reviewPump(tester, const SizedBox.shrink());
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
          final restored = AnalysisSession.fromTree(
            NativeTree.fromJson(saved['tree'] as Map),
          );
          await reviewPump(tester, const SizedBox.shrink());
          await reviewPump(
            tester,
            MaterialApp(
              home: AnalysisBoardPage(
                initialSession: restored,
                maiaElo: 1600,
                evaluator: (_) async => const StockfishReview(0, ''),
                maiaEvaluator: (_, _) async => null,
              ),
            ),
          );
          await reviewTap(tester, find.byTooltip('Computer analysis'));
          expect(
            tester.widget<AnalysisGraph>(find.byType(AnalysisGraph)).scores,
            hasLength(session.positions.length),
          );
        }
        expect(tester.takeException(), isNull);
        await reviewPump(tester, const SizedBox.shrink());
      },
    );
  }

  for (final share in [false, true]) {
    for (final extend in [false, true]) {
      testWidgets(
        '${share ? 'Share' : 'Save'} honors the played line and Include analysis; extend=$extend',
        (tester) async {
          final pgn = annotate(game);
          final source = NativeTree.fromPgn(pgn);
          source.playedPath =
              source.playedPath.truncate(1) +
              source.root.children.first.children[1].id;
          NativeTree? changed;
          String? sent;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, (call) async {
                if (call.method == (share ? 'sharePgn' : 'savePgnFile')) {
                  sent = (call.arguments as Map)['pgn'] as String;
                  return true;
                }
                return null;
              });
          await reviewPump(
            tester,
            reviewContract(
              source: source,
              initialPath: source.playedPath,
              onSessionChanged: (tree, _, _) async => changed = tree.copy(),
              evaluator: (_) async => const StockfishReview(0, ''),
              maiaEvaluator: (_, _) async => null,
            ),
          );
          if (extend) {
            reviewBoard(tester).onMove!(dc.NormalMove.fromUci('g1f3'));
            await tester.pumpAndSettle();
            expect(changed!.root.mainline.map((n) => n.sanMove.san), [
              'e4',
              'c5',
              'Nf3',
            ]);
          }
          await reviewTap(tester, find.byType(PopupMenuButton<String>));
          await reviewTap(
            tester,
            find.byKey(const ValueKey('include-analysis-annotations')),
          );
          expect(find.text('Save PGN file'), findsOneWidget);
          expect(find.text('Share PGN'), findsOneWidget);
          await tester.tap(find.text(share ? 'Share PGN' : 'Save PGN file'));
          await pumpUntil(tester, () => sent != null);
          expect(
            AnalysisSession.fromPgn(sent!).sanMoves,
            extend ? ['e4', 'c5', 'Nf3'] : ['e4', 'c5'],
          );
          expect(
            sent,
            contains('Nc6'),
          ); // The former line survives as an unplayed RAV.
          expect(sent, isNot(contains('[%eval')));
          expect(sent, contains('my note'));
          expect(pgn, contains('[%eval'));
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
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
          await reviewPump(
            tester,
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
          await tester.longPress(find.byKey(const ValueKey('recent-game-a')));
          await tester.pumpAndSettle();
          await reviewTap(tester, find.byKey(const ValueKey('recent-game-b')));
          await reviewTap(
            tester,
            find.byKey(const ValueKey('export-selected-games')),
          );
          expect(
            tester
                .widget<CheckboxListTile>(find.byType(CheckboxListTile))
                .value,
            isTrue,
          );
          if (!include) {
            await reviewTap(
              tester,
              find.byKey(const ValueKey('include-analysis-annotations')),
            );
          }
          await tester.tap(find.text(share ? 'Share PGN' : 'Save PGN file'));
          await pumpUntil(tester, () => sent != null);
          final exported = dc.PgnGame.parseMultiGamePgn(sent!);
          expect(exported, hasLength(2));
          expect(sent!.contains('[%eval'), include);
          expect(sent, contains('my note'));
          expect(source, contains('[%eval'));
          await reviewPump(tester, const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets(
    'failed persistence reports an error without preventing graph display',
    (tester) async {
      await reviewPump(
        tester,
        reviewContract(
          source: NativeTree.fromPgn(game),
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
      );
      await reviewTap(tester, find.byTooltip('Computer analysis'));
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
      await reviewPump(tester, const SizedBox.shrink());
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
      await reviewTap(tester, find.byType(PopupMenuButton<bool>));
      expect(find.text(strings.includeAnalysisAnnotations), findsOneWidget);
      await reviewTap(
        tester,
        find.byKey(const ValueKey('include-analysis-annotations')),
      );
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      await reviewPump(tester, const SizedBox.shrink());
    });
  }
}
