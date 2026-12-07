import 'fixtures/view.dart';
import 'fixtures/pump_io.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recent_games_pgn_export_test.dart' show annotated, incomplete, setup;
import 'fixtures/pgn_import_contract.dart';

import 'dart:async';

const game =
    '[Event "Transfer"]\n[White "Alice"]\n[Black "Bob"]\n\n1. e4 {note} e5 *';

class ControlledImportRepository extends SessionRepository {
  ControlledImportRepository(super.directory);
  final entered = Completer<void>();
  final finished = Completer<PgnImportResult>();
  void Function(PgnImportProgress)? update;
  @override
  Future<PgnImportResult> importCollection(
    PgnCollection collection, {
    void Function(PgnImportProgress)? onProgress,
  }) {
    update = onProgress;
    entered.complete();
    return finished.future;
  }
}

void main() {
  group('Core behavior', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory dir;
    late SessionRepository store;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dir = await Directory.systemTemp.createTemp('maia-collection-');
      store = SessionRepository(dir);
    });
    tearDown(() async {
      ActiveSessionStore.setTestRepository(null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(maiaEngineChannel, null);
      await dir.delete(recursive: true);
    });
    Future<Map<String, String>> files() async => {
      await for (final file in dir.list(recursive: true))
        if (file is File) file.path: base64Encode(await file.readAsBytes()),
    };
    Future<void> waitForMessage(WidgetTester tester, String message) async {
      for (var i = 0; i < 150 && find.text(message).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(message), findsOneWidget);
    }

    Future<void> waitForCondition(
      WidgetTester tester,
      bool Function() ready,
    ) async {
      for (var i = 0; i < 150 && !ready(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(ready(), isTrue);
    }

    Future<Map<String, dynamic>> readCheckpoint(WidgetTester tester) async {
      // Read through a fresh repository on the real event loop. Waiting on the
      // UI repository's write queue here would prevent fake-clock continuations
      // from advancing while an autosave is in flight.
      for (var i = 0; i < 150; i++) {
        final saved = await tester.runAsync(
          () => SessionRepository(dir).load(),
        );
        if (saved != null) return saved;
        await tester.pump(const Duration(milliseconds: 20));
      }
      fail('Expected an analysis checkpoint');
    }

    test(
      'collection parsing retains every game, comments, variations and clocks',
      () async {
        const fake =
            '[Event "Real"]\n\n{ Comment\n\n[Event "Fake"]\n* 0-1 }\n1. e4 *';
        final parsed = await PgnCollection.parse(
          '$annotated\n$incomplete\n$setup\n$fake',
        );
        expect(parsed.games, hasLength(4));
        expect(parsed.games.first, contains('[%clk 0:04:58]'));
        expect(parsed.games.first, contains('café'));
        expect(parsed.games.first, contains('1... c5'));
        expect(parsed.games.last, contains('Fake'));
        expect(parsed.games[2], contains('[FEN '));
        expect(
          (await PgnCollection.parse('1. e4 *\n1. d4 *')).games,
          hasLength(2),
        );
        expect(() => parsed.games.add('*'), throwsUnsupportedError);
      },
    );
    test(
      'illegal later moves or unsafe setup reject the whole collection',
      () async {
        for (final source in [
          '$incomplete\n\n[Event "Invalid"]\n\n1. e5 *',
          '$incomplete\n\n[SetUp "1"]\n[FEN "8/8/8/8/8/8/8/8 w - - 0 1"]\n\n*',
        ]) {
          await expectLater(PgnCollection.parse(source), throwsFormatException);
        }
        expect(await files(), isEmpty);
      },
    );
    test(
      'collection grammar follows native leniency while retaining raw input',
      () async {
        final unclosed = await PgnCollection.parse(
          '$incomplete\n\n[Event "Notes"]\n\n{ unclosed',
        );
        expect(unclosed.games, hasLength(2));
        expect(unclosed.games.last, endsWith('{ unclosed'));
        final trailing = await PgnCollection.parse('$incomplete\n\nnot a PGN');
        expect(trailing.games, [incomplete]);
        expect(await files(), isEmpty);
      },
    );
    test('footer and junk filtering preserves genuine empty FEN games atomically', () async {
      final collection = await PgnCollection.parse(
        '1. e4 *\n\nCopyright example.org\n------------------------------',
      );
      expect(collection.games, ['1. e4 *']);
      expect((await store.importCollection(collection)).imported, 1);
      final before = await files();
      for (final junk in ['R' * 4096, '*', '1-0', '\u0000PNG']) {
        await expectLater(PgnCollection.parse(junk), throwsFormatException);
        expect(await files(), before);
      }
      const empty =
          '[SetUp "1"]\n[FEN "8/8/8/8/8/5k2/8/7K w - - 0 1"]\n[Result "*"]\n*';
      expect((await PgnCollection.parse(empty)).games, [empty]);
    });
    test(
      'old long Recent games remain readable without creating unreadable files',
      () async {
        await store.save({
          'type': 'game',
          'recentState': 'active',
          'pgn': '1. d4 d5 *',
        });
        final pgn = '${List.filled(500, 'Nf3 Nf6 Ng1 Ng8').join(' ')} Nf3 *';
        final archive = File('${dir.path}/games/overlong-original.json');
        await archive.parent.create(recursive: true);
        await archive.writeAsString(
          jsonEncode({
            'version': 1,
            'id': 'overlong-original',
            'data': {
              'schema': 1,
              'type': 'game',
              'recentState': 'incomplete',
              'pgn': pgn,
            },
          }),
        );
        for (var attempt = 0; attempt < 2; attempt++) {
          final opened = await store.open('overlong-original');
          expect(
            AnalysisSession.fromPgn(opened!['pgn'] as String).sanMoves,
            hasLength(2001),
          );
          final tree = NativeTree.fromPgn(pgn).copy();
          expect(tree.playedPath.size, 2001);
          expect(
            tree.canAddMoveAt(tree.playedPath, dc.Move.parse('g8f6')!),
            isTrue,
          );
          expect(
            (jsonDecode(await archive.readAsString()) as Map)['data']['pgn'],
            pgn,
          );
          expect(
            (await files()).keys.where((name) => name.contains('.unreadable-')),
            isEmpty,
          );
        }
        expect((await store.load())!['pgn'], pgn);
      },
    );
    test(
      '1,000 genuine comments survive import, normalization and native copy',
      () async {
        final notes = List.generate(
          1000,
          (i) => '{Genuine comment $i}',
        ).join(' ');
        final collection = await PgnCollection.parse('1. e4 $notes *');
        final session = AnalysisSession.fromPgn(collection.games.single);
        final tree = NativeTree.fromPgn(session.pgn).copy();
        final comments = tree.root.children.single.comments!;
        expect(comments, hasLength(1000));
        expect(comments.first.text, 'Genuine comment 0');
        expect(comments.last.text, 'Genuine comment 999');
        await store.importCollection(collection);
        expect(
          (await store.recent()).single.data['pgn'],
          collection.games.single,
        );
      },
    );
    testWidgets('5,004-ply legal import opens, navigates and exports', (
      tester,
    ) async {
      final source = '${List.filled(1251, 'Nf3 Nf6 Ng1 Ng8').join(' ')} *';
      final collection = (await tester.runAsync(
        () => PgnCollection.parse(source),
      ))!;
      await tester.runAsync(() => store.importCollection(collection));
      final record = (await tester.runAsync(store.recent))!.single;
      final selected = (await tester.runAsync(() => store.open(record.id)))!;
      final session = AnalysisSession.fromPgn(selected['pgn'] as String);
      expect(session.sanMoves, hasLength(5004));
      expect(
        (await tester.runAsync(() => store.readPgnForExport(record.id)))!,
        source,
      );
      ActiveSessionStore.setTestRepository(store);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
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
      await tester.pump();
      expect(
        tester
            .widget<MoveHistoryNavigator>(
              find.byKey(const ValueKey('analysis-controls')),
            )
            .canGoForward,
        isTrue,
      );
      final elapsed = Stopwatch()..start();
      await tester.longPress(find.byKey(const ValueKey('next-move-button')));
      await tester.pump();
      elapsed.stop();
      expect(
        tester
            .widget<MoveHistoryNavigator>(
              find.byKey(const ValueKey('analysis-controls')),
            )
            .canGoForward,
        isFalse,
      );
      final step = Stopwatch()..start();
      await tester.tap(find.byKey(const ValueKey('previous-move-button')));
      await tester.pump();
      step.stop();
      expect(
        tester
            .widget<MoveHistoryNavigator>(
              find.byKey(const ValueKey('analysis-controls')),
            )
            .canGoForward,
        isTrue,
      );
      debugPrint(
        '5,004-ply navigation: endpoint=${elapsed.elapsedMilliseconds}ms, step=${step.elapsedMilliseconds}ms',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
    test('import and export accept the same 5 MiB UTF-8 boundary', () async {
      expect(AnalysisSession.maxPgnBytes, 5 * 1024 * 1024);
      expect(RecentGamesPgn.maxBytes, AnalysisSession.maxPgnBytes);
      const prefix = '[Event "Large"]\n[Result "*"]\n\n{ ';
      const suffix = ' }\n*';
      for (final delta in [0, 1]) {
        final text =
            '$prefix${'x' * (AnalysisSession.maxPgnBytes + delta - prefix.length - suffix.length)}$suffix';
        expect(utf8.encode(text).length, AnalysisSession.maxPgnBytes + delta);
        if (delta == 0) {
          expect((await PgnCollection.parse(text)).games, hasLength(1));
        } else {
          await expectLater(PgnCollection.parse(text), throwsFormatException);
        }
      }
      final unicode = '{${'😀' * (AnalysisSession.maxPgnBytes ~/ 4)}} *';
      expect(unicode.length, lessThan(AnalysisSession.maxPgnBytes));
      await expectLater(PgnCollection.parse(unicode), throwsFormatException);
    });
    test(
      'a greater-than-2-MiB exported collection imports completely',
      () async {
        const prefix = '[Event "Large"]\n\n';
        final game = '$prefix{${'x' * (1100 * 1024)}} 1. e4 *';
        final exported = await RecentGamesPgn.export([
          'a',
          'b',
          'c',
        ], (id) async => game.replaceFirst('Large', 'Large $id'));
        expect(utf8.encode(exported).length, greaterThan(2 * 1024 * 1024));
        expect(
          (await store.importCollection(await PgnCollection.parse(exported)))
              .imported,
          3,
        );
        final recent = await SessionRepository(dir).recent();
        expect(recent, hasLength(3));
        for (final entry in recent) {
          expect(entry.isIncomplete, isTrue);
          expect(await store.readPgnForExport(entry.id), contains('1. e4 *'));
        }
      },
    );
    test('import retains current checkpoints, dates, names and every game; open/delete work after restart', () async {
      await store.save({
        'type': 'game',
        'pgn': '[Event "Current"]\n\n$incomplete',
        'recentState': 'active',
      });
      final before = await files();
      final collection = await PgnCollection.parse(
        '$annotated\n$incomplete\n$setup',
      );
      expect((await store.importCollection(collection)).imported, 3);
      final after = await files();
      for (final entry in before.entries) {
        expect(after[entry.key], entry.value);
      }
      final reopened = SessionRepository(dir);
      final games = await reopened.recent();
      expect(games, hasLength(3));
      final named = games.firstWhere((g) => g.title == 'Player — Maia');
      expect(named.history.playedOn, '2026-11-13');
      expect(named.resultLabel, '1-0');
      expect(games.where((g) => g.isIncomplete), hasLength(2));
      expect((await reopened.open(named.id))!['importedPgn'], isTrue);
      await reopened.deleteMany(games.map((g) => g.id));
      expect(
        (await SessionRepository(
          dir,
        ).recent()).where((g) => g.data['importedPgn'] == true),
        isEmpty,
      );
    });
    for (final (result, movetextOnly) in [
      for (final result in ['1-0', '0-1', '1/2-1/2', '*', null])
        (result, false),
      ('1-0', true),
      ('1/2-1/2', true),
    ]) {
      testWidgets(
        'imported ${result ?? 'headerless'} ${movetextOnly ? 'movetext-only' : 'header'} opens read-only Review without writes or re-import duplicates',
        (tester) async {
          ActiveSessionStore.setTestRepository(store);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
          final imported = movetextOnly
              ? '[White "Alice"]\n[Black "Bob"]\n\n1. e4 $result'
              : result == null
              ? '1. e4 e5'
              : annotated
                    .replaceAll('"1-0"', '"$result"')
                    .replaceFirst('Nc6 1-0', 'Nc6 $result');
          final collection = (await tester.runAsync(
            () => PgnCollection.parse(
              result == null ? imported : '$imported\n$incomplete',
            ),
          ))!;
          final expectedGames = result == null ? 1 : 2;
          expect(
            (await tester.runAsync(() => store.importCollection(collection)))!
                .imported,
            expectedGames,
          );
          final before = (await tester.runAsync(store.recent))!;
          final importedId = before
              .singleWhere((g) => g.data['pgn'] == collection.games.first)
              .id;
          final recentRow = find.byKey(ValueKey('recent-game-$importedId'));
          final originalFiles = (await tester.runAsync(files))!;
          await tester.pumpWidget(
            MaterialApp(
              home: GamePage(
                maiaEvaluator: (_, _) async => Float32List(4352),
                reviewEvaluator: (_) async => const StockfishReview(0, ''),
              ),
            ),
          );
          await waitForCondition(
            tester,
            () =>
                tester
                    .widget<OutlinedButton>(
                      find.byKey(const ValueKey('home-recent-games')),
                    )
                    .onPressed !=
                null,
          );
          await tester.tap(find.byKey(const ValueKey('home-recent-games')));
          await waitForCondition(tester, () => recentRow.evaluate().isNotEmpty);
          if (movetextOnly) {
            final importedGame = before.singleWhere((g) => g.id == importedId);
            expect(importedGame.resultLabel, result);
            expect(importedGame.outcome, RecentGameOutcome.unknown);
            for (final brightness in Brightness.values) {
              expect(importedGame.outcome.colorFor(brightness), isNull);
            }
            final text = tester.widget<Text>(
              find.descendant(of: recentRow, matching: find.text(result!)),
            );
            expect(
              text.style?.color,
              Theme.of(tester.element(recentRow)).textTheme.bodyMedium?.color,
            );
            expect(
              await tester.runAsync(() => store.readPgnForExport(importedId)),
              imported,
            );
          }
          await tester.tap(recentRow);
          await waitForCondition(
            tester,
            () => find.byType(ReviewPage).evaluate().isNotEmpty,
          );
          final review = tester.widget<ReviewPage>(find.byType(ReviewPage));
          expect(review.editableMainline, isFalse);
          expect(review.source.headers['Result'], result ?? '*');
          expect(review.continuePlaying, result == null || result == '*');
          expect(
            find.byKey(const ValueKey('game-conclusion-dialog')),
            findsNothing,
          );
          expect((await tester.runAsync(files))!, originalFiles);
          await tester.binding
              .handlePopRoute(); // Return without analysis or edits.
          await waitForCondition(tester, () => recentRow.evaluate().isNotEmpty);
          expect((await tester.runAsync(files))!, originalFiles);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          final reimport = (await tester.runAsync(
            () => store.importCollection(collection),
          ))!;
          expect(reimport.imported, 0);
          expect(reimport.duplicates, expectedGames);
          final after = (await tester.runAsync(store.recent))!;
          expect(after.map((game) => game.id), before.map((game) => game.id));
          // Headerless export adds Result metadata; test original-file identity above.
          if (result != null) {
            final exported = (await tester.runAsync(
              () => RecentGamesPgn.export(
                after.map((game) => game.id).toList(),
                store.readPgnForExport,
              ),
            ))!;
            final roundTrip = (await tester.runAsync(
              () async =>
                  store.importCollection(await PgnCollection.parse(exported)),
            ))!;
            expect(roundTrip.imported, 0);
            expect(roundTrip.duplicates, expectedGames);
          }
        },
      );
    }
    test('failed publication exposes no partial import and leaves the active game untouched', () async {
      await store.save({
        'type': 'game',
        'pgn': '[Event "Current"]\n\n$incomplete',
        'recentState': 'active',
      });
      await File('${dir.path}/games').writeAsString('obstruction');
      final before = await files();
      final collection = await PgnCollection.parse('$annotated\n$incomplete');
      await expectLater(
        store.importCollection(collection),
        throwsA(isA<FileSystemException>()),
      );
      expect(await files(), before);
      expect(
        await dir
            .list()
            .where((entry) => entry.path.endsWith('.pending'))
            .isEmpty,
        isTrue,
      );
    });
    test(
      'Mobile Maia names retain the recorded rating and player side',
      () async {
        final collection = await PgnCollection.parse(
          '[White "Player"]\n[Black "Maia-3 79M (2400)"]\n\n1. e4 *\n\n'
          '[White "Maia-3 79M (1200)"]\n[Black "Player"]\n\n1. d4 *',
        );
        await store.importCollection(collection);
        final games = await store.recent();
        final white = games.firstWhere((g) => g.data['playerIsWhite'] == true);
        final black = games.firstWhere((g) => g.data['playerIsWhite'] == false);
        expect(white.data['elo'], 2400);
        expect(black.data['elo'], 1200);
        expect((await store.open(black.id))!['elo'], 1200);
      },
    );
    for (final (method, selection) in <(String, int?)>[
      ('file', 0),
      ('paste', 1),
      ('paste', null),
    ]) {
      testWidgets(
        '$method analysis chooser preserves data (selection=$selection)',
        (tester) async {
          ActiveSessionStore.setTestRepository(store);
          await tester.runAsync(
            () => store.save({'type': 'game', 'pgn': '1. d4 d5 *'}),
          );
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(
                maiaEngineChannel,
                (call) async => call.method == 'openPgnFile'
                    ? '$annotated\n$incomplete'
                    : null,
              );
          final initial = AnalysisSession.fromPgn('1. c4 *');
          await tester.pumpWidget(
            MaterialApp(
              navigatorObservers: [maiaRouteObserver],
              home: AnalysisBoardPage(
                initialSession: initial,
                maiaElo: 1600,
                evaluator: (_) async => const StockfishReview(0, ''),
                maiaEvaluator: (_, _) async => null,
              ),
            ),
          );
          await tester.pumpAndSettle();
          final originalState = tester.state(find.byType(ReviewPage));
          final checkpoint = await readCheckpoint(tester);
          final originalFiles = await tester.runAsync(files);
          await tester.tap(find.byKey(const ValueKey('analysis-actions-menu')));
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(method == 'file' ? 'Open PGN file' : 'Import PGN'),
          );
          if (method == 'paste') {
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byType(TextField),
              '$annotated\n$incomplete',
            );
            await tester.tap(find.widgetWithText(FilledButton, 'Load'));
          }
          await waitForCondition(
            tester,
            () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
          );
          expect(await readCheckpoint(tester), checkpoint);
          expect(await tester.runAsync(files), originalFiles);
          if (selection == null) {
            await tester.binding.handlePopRoute();
            await waitForCondition(
              tester,
              () =>
                  find.byType(ReviewPage).evaluate().length == 1 &&
                  identical(
                    tester.state(find.byType(ReviewPage)),
                    originalState,
                  ),
            );
            expect(tester.state(find.byType(ReviewPage)), same(originalState));
            expect(await readCheckpoint(tester), checkpoint);
            expect(await tester.runAsync(files), originalFiles);
          } else {
            final expected = AnalysisSession.fromPgn(
              selection == 0 ? annotated : incomplete,
            );
            await tester.tap(find.byKey(ValueKey('pgn-game-$selection')));
            await waitForCondition(
              tester,
              () =>
                  find.byType(PgnGamesPage).evaluate().isEmpty &&
                  find.byType(ReviewPage).evaluate().isNotEmpty &&
                  AnalysisSession.fromTree(
                        tester
                            .widget<ReviewPage>(find.byType(ReviewPage))
                            .source,
                      ).positions.last ==
                      expected.positions.last,
            );
            final page = tester.widget<ReviewPage>(find.byType(ReviewPage));
            expect(
              AnalysisSession.fromTree(page.source).positions,
              expected.positions,
            );
            expect(
              tester
                  .widget<AnalysisBoardPage>(find.byType(AnalysisBoardPage))
                  .initialSession
                  .pgn,
              expected.pgn,
            );
            if (selection == 0) {
              void expectAnnotated(NativeTree tree) {
                expect(tree.headers['Event'], 'Annotated');
                expect(tree.headers['Date'], '2026.11.13');
                expect(tree.headers['Result'], '1-0');
                expect(
                  tree.comments.single.text,
                  'Opening note with [Result "0-1"] and * inside a comment',
                );
                expect(AnalysisSession.fromTree(tree).sanMoves, [
                  'e4',
                  'e5',
                  'Nf3',
                  'Nc6',
                ]);
                final e4 = tree.root.children.single;
                expect(e4.comments!.single.text, 'café');
                expect(e4.comments!.single.clock, const Duration(seconds: 298));
                expect(e4.children.map((node) => node.sanMove.san), [
                  'e5',
                  'c5',
                ]);
                expect(e4.children[1].comments!.single.text, 'Sicilian');
                expect(e4.children.first.children.single.nags, [1]);
              }

              expectAnnotated(page.source);
              expectAnnotated(NativeTree.fromPgn(page.source.export()));
            }
            await tester.binding.handlePopRoute();
            await waitForCondition(
              tester,
              () => find.byType(PgnGamesPage).evaluate().isNotEmpty,
            );
            expect(find.byType(PgnGamesPage), findsOneWidget);
            expect(await readCheckpoint(tester), checkpoint);
            await tester.binding.handlePopRoute();
            await waitForCondition(
              tester,
              () =>
                  find.byType(ReviewPage).evaluate().length == 1 &&
                  identical(
                    tester.state(find.byType(ReviewPage)),
                    originalState,
                  ),
            );
            expect(tester.state(find.byType(ReviewPage)), same(originalState));
            expect(await readCheckpoint(tester), checkpoint);
          }
          expect(
            (await tester.runAsync(() => SessionRepository(dir).recent()))!
                .where((g) => g.data['importedPgn'] == true),
            isEmpty,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets(
        '${locale.languageCode} collection completion fits at 200% text',
        (tester) async {
          ActiveSessionStore.setTestRepository(store);
          setTestView(tester, const Size(320, 640));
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
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () =>
                        PgnFiles.importText(context, '$annotated\n$incomplete'),
                    child: const Text('Import'),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Import'));
          final message = strings.pgnCollectionImported(2);
          expect(message, isNot(contains('#')));
          await waitForMessage(tester, message);
          expect((await tester.runAsync(() => store.recent()))!, hasLength(2));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
    for (final result in ['1-0', '0-1', '1/2-1/2', '*']) {
      test(
        'opening an imported $result is read-only and annotation saves retain identity',
        () async {
          await store.save({
            'type': 'game',
            'recentState': 'active',
            'pgn': '1. d4 d5 *',
          });
          final collection = await PgnCollection.parse(
            '[White "Alice"]\n[Black "Maia-3 79M (2000)"]\n[Result "$result"]\n\n; Preserve this explanation\n1. e4 $result',
          );
          await store.importCollection(collection);
          final game = (await store.recent()).single;
          final before = await files();
          final selected = (await store.open(game.id))!;
          expect(selected['importedSessionId'], game.id);
          expect(await files(), before);
          expect((await store.load())!['pgn'], '1. d4 d5 *');
          final tree = NativeTree.fromPgn(selected['pgn'] as String);
          tree.comments = [dc.PgnComment.fromPgn('Explicit analysis note')];
          final saving = store.saveImportedAnnotations(game.id, tree);
          tree.comments = [dc.PgnComment.fromPgn('Later unsaved mutation')];
          await saving;
          final after = (await store.recent()).single;
          expect(after.id, game.id);
          expect(after.updatedAt, game.updatedAt);
          expect(after.history.toJson(), game.history.toJson());
          expect(after.title, 'Alice — Maia-3 79M (2000)');
          expect(after.data['pgn'], contains('Explicit analysis note'));
          expect(
            NativeTree.fromJson(after.data['tree'] as Map).comments.single.text,
            'Explicit analysis note',
          );
          expect((await store.importCollection(collection)).duplicates, 1);
          expect((await store.load())!['pgn'], '1. d4 d5 *');
        },
      );
    }
    testWidgets(
      'unfinished imported Review returns to Recent and Continue asks settings at its end',
      (tester) async {
        ActiveSessionStore.setTestRepository(store);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (_) async => null);
        await tester.runAsync(
          () async => store.importCollection(
            await PgnCollection.parse(
              '[White "Alice"]\n[Black "Bob"]\n[Result "*"]\n1. e4 e5 *',
            ),
          ),
        );
        final before = (await tester.runAsync(files))!;
        Widget host() => MaterialApp(
          home: GamePage(
            maiaEvaluator: (_, _) async => Float32List(4352),
            reviewEvaluator: (_) async => const StockfishReview(0, ''),
          ),
        );
        await tester.pumpWidget(host());
        await waitForCondition(
          tester,
          () =>
              tester
                  .widget<OutlinedButton>(
                    find.byKey(const ValueKey('home-recent-games')),
                  )
                  .onPressed !=
              null,
        );
        await tester.tap(find.byKey(const ValueKey('home-recent-games')));
        await waitForMessage(tester, 'Alice — Bob');
        await tester.tap(find.text('Alice — Bob'));
        await waitForCondition(
          tester,
          () => find.byType(ReviewPage).evaluate().isNotEmpty,
        );
        final review = tester.widget<ReviewPage>(find.byType(ReviewPage));
        expect(review.editableMainline, isFalse);
        expect(review.source.mainline.sanMoves, ['e4', 'e5']);
        expect(review.source.headers['Result'], '*');
        expect((await tester.runAsync(files))!, before);
        await tester.tap(find.byKey(const ValueKey('continue-playing')));
        await waitForCondition(
          tester,
          () => find.byType(AlertDialog).evaluate().isNotEmpty,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Side'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Time control'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
        await tester.pumpAndSettle();
        // Canceling continuation leaves the import a document.
        expect(
          (await pumpIo(tester, store.recent)).single.data['pgn'],
          contains('1. e4 e5 *'),
        );
        await tester.pageBack();
        await waitForMessage(tester, 'Alice — Bob');
        await tester.tap(find.text('Alice — Bob'));
        await waitForCondition(
          tester,
          () => find
              .byKey(const ValueKey('continue-playing'))
              .hitTestable()
              .evaluate()
              .isNotEmpty,
        );
        await tester.tap(find.byKey(const ValueKey('continue-playing')));
        await waitForCondition(
          tester,
          () => find
              .byKey(const ValueKey('continuation-start-game'))
              .evaluate()
              .isNotEmpty,
        );
        await tester.tap(find.byKey(const ValueKey('continuation-start-game')));
        await waitForCondition(
          tester,
          () =>
              tester
                  .widgetList<GamePage>(
                    find.byType(GamePage, skipOffstage: false),
                  )
                  .length ==
              2,
        );
        final child = tester
            .widgetList<GamePage>(find.byType(GamePage, skipOffstage: false))
            .last;
        expect(
          child.startingFen,
          review.source.root.nodeAt(review.source.playedPath).position.fen,
        );
        expect(
          child.startingPositionHistory,
          AnalysisSession.fromPgn('1. e4 e5 *').positions,
        );
        expect(child.startingSide, PlayerSide.white);
        final entries = await pumpIo(tester, store.recent);
        expect(
          entries
              .where((entry) => entry.data['importedPgn'] == true)
              .single
              .data['pgn'],
          '[White "Alice"]\n[Black "Bob"]\n[Result "*"]\n1. e4 e5 *',
        );
        await waitForCondition(
          tester,
          () =>
              find
                  .byKey(const ValueKey('game-home-button'))
                  .hitTestable()
                  .evaluate()
                  .isNotEmpty &&
              tester
                      .widget<IconButton>(
                        find.byKey(const ValueKey('game-home-button')),
                      )
                      .onPressed !=
                  null,
        );
        await tester.tap(find.byKey(const ValueKey('game-home-button')));
        await waitForCondition(
          tester,
          () => find
              .widgetWithText(FilledButton, 'Continue')
              .evaluate()
              .isNotEmpty,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
        await waitForCondition(
          tester,
          () =>
              find.byType(ReviewPage).evaluate().isEmpty &&
              find.byType(RecentGamesPage).evaluate().isEmpty &&
              find.text('Play').evaluate().isNotEmpty,
        );
        expect(find.byType(RecentGamesPage), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
  group('Import recovery and duplicates', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    late Directory dir;
    late SessionRepository store;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      dir = await Directory.systemTemp.createTemp('maia-import-hardening-');
      store = SessionRepository(dir);
    });
    tearDown(() async {
      ActiveSessionStore.setTestRepository(null);
      PgnFiles.setTestParser(null);
      await dir.delete(recursive: true);
    });
    Future<Map<String, String>> files() async => {
      await for (final file in dir.list(recursive: true, followLinks: false))
        if (file is File) file.path: base64Encode(await file.readAsBytes()),
    };
    test('skip duplicates within the collection and on repeat import after restart', () async {
      final collection = await PgnCollection.parse('$game\n\n$game');
      final first = await store.importCollection(collection);
      expect(first.imported, 1);
      expect(first.duplicates, 1);
      final before = await files();
      final second = await SessionRepository(dir).importCollection(collection);
      expect(second.imported, 0);
      expect(second.duplicates, 2);
      expect(await files(), before);
      expect(await store.recent(), hasLength(1));
    });
    test('existing active and archived games match despite line endings and outer whitespace', () async {
      await store.save({'type': 'game', 'pgn': game, 'recentState': 'active'});
      await store.startNew();
      final other = game.replaceFirst('Transfer', 'Current');
      await store.save({'type': 'game', 'pgn': other, 'recentState': 'active'});
      final before = await files();
      final imported = await store.importCollection(
        await PgnCollection.parse(
          ' \n${game.replaceAll('\n', '\r\n')}\n\n$other\n ',
        ),
      );
      expect(imported.imported, 0);
      expect(imported.duplicates, 2);
      expect(await files(), before);
    });
    test(
      'metadata, comment, variation and clock differences are kept',
      () async {
        final versions = [
          game,
          game.replaceFirst('Alice', 'Carol'),
          '[Date "2026.10.13"]\n$game',
          '[Date "2026.10.14"]\n$game',
          game.replaceFirst('note', 'another note'),
          game.replaceFirst('e5 *', 'e5 (1... c5) *'),
          game.replaceFirst('note', '[%clk 0:04:58]'),
          game.replaceFirst('[Event', '[Source "Personal"]\n[Event'),
        ];
        final result = await store.importCollection(
          await PgnCollection.parse(versions.join('\n\n')),
        );
        expect(result.imported, versions.length);
        expect(result.duplicates, 0);
        expect(await store.recent(), hasLength(versions.length));
      },
    );
    test(
      'duplicate detection uses readable archive backup without modifying it',
      () async {
        final imported = await store.importCollection(
          await PgnCollection.parse('$game\n$game'),
        );
        expect(imported.imported, 1);
        final record =
            (await dir
                    .list(recursive: true)
                    .where((e) => e is File && e.path.endsWith('.json'))
                    .toList())
                .single;
        await File(record.path).copy('${record.path}.previous');
        await File(record.path).writeAsString('{broken');
        final before = await files();
        final result = await store.importCollection(
          await PgnCollection.parse('$game\n$game'),
        );
        expect(result.imported, 0);
        expect(result.duplicates, 2);
        expect(await files(), before);
      },
    );
    test('startup removes only abandoned import directories, preserving checkpoints and links', () async {
      await store.save({'type': 'game', 'pgn': game, 'recentState': 'active'});
      final active = await File('${dir.path}/active.json').readAsString();
      final abandoned = Directory('${dir.path}/.import-123-456.pending');
      await abandoned.create();
      await File('${abandoned.path}/partial.json.pending')
          .writeAsString('{broken');
      final unrelated = Directory('${dir.path}/.import-other.pending');
      await unrelated.create();
      final outside = await Directory.systemTemp.createTemp(
        'maia-import-link-target-',
      );
      addTearDown(() => outside.delete(recursive: true));
      final target = File('${outside.path}/keep');
      await target.writeAsString('keep');
      await Link('${dir.path}/.import-789-123.pending').create(outside.path);
      await File('${dir.path}/active.json.pending').writeAsString('{partial');
      final restarted = SessionRepository(dir);
      expect((await restarted.load())!['pgn'], game);
      expect(await abandoned.exists(), isFalse);
      expect(await unrelated.exists(), isTrue);
      expect(await target.readAsString(), 'keep');
      expect(await File('${dir.path}/active.json').readAsString(), active);
      expect(await File('${dir.path}/active.json.pending').exists(), isTrue);
      expect(
        await Link('${dir.path}/.import-789-123.pending').exists(),
        isTrue,
      );
    });
    test(
      'another repository never cleans a live import staging directory',
      () async {
        final collection = await PgnCollection.parse(
          List.generate(
            1000,
            (i) => game.replaceFirst('Transfer', 'Live $i'),
          ).join('\n\n'),
        );
        final inspected = Completer<void>();
        Future<void>? inspection;
        final operation = store.importCollection(
          collection,
          onProgress: (progress) {
            // This report follows the duplicate scan and at least one staged write.
            if (progress.completed > collection.games.length + 1 &&
                inspection == null &&
                progress.fraction < 1) {
              inspection = () async {
                final staging = await dir
                    .list()
                    .where((e) => e is Directory && e.path.endsWith('.pending'))
                    .toList();
                expect(staging, hasLength(1));
                expect(await SessionRepository(dir).recent(), isEmpty);
                inspected.complete();
              }();
            }
          },
        );
        expect((await operation).imported, 1000);
        expect(inspection, isNotNull);
        await inspection;
        expect(inspected.isCompleted, isTrue);
        expect(await SessionRepository(dir).recent(), hasLength(1000));
      },
    );
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets(
        'import progress and duplicate summary at 320px / 200% ${locale.languageCode}',
        (tester) async {
          final controlled = ControlledImportRepository(dir);
          ActiveSessionStore.setTestRepository(controlled);
          setTestView(tester, const Size(320, 720));
          final strings = await AppLocalizations.delegate.load(locale);
          Future<AnalysisSession?>? operation;
          await importScreen(
            tester,
            label: 'Import',
            onTap: (context) =>
                operation = PgnFiles.importText(context, '$game\n$game'),
            wrap: (screen) => MaterialApp(
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: screen,
            ),
          );
          await tester.tap(find.text('Import'));
          await tester.pump();
          expect(
            find.byKey(const ValueKey('pgn-import-progress')),
            findsNothing,
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(
            find.byKey(const ValueKey('pgn-import-progress')),
            findsOneWidget,
          );
          expect(find.text(strings.pgnImportProgress), findsOneWidget);
          expect(importProgress(tester), 0);
          for (var i = 0; i < 100 && !controlled.entered.isCompleted; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump();
          }
          expect(controlled.entered.isCompleted, isTrue);
          controlled.update!(const PgnImportProgress(5, 10));
          await tester.pump();
          expect(importProgress(tester), 0.75);
          expect(tester.takeException(), isNull);
          await tester.binding.handlePopRoute();
          await tester.pump();
          expect(
            find.byKey(const ValueKey('pgn-import-progress')),
            findsOneWidget,
          );
          controlled.finished.complete(const PgnImportResult(1, 1));
          final summary = strings.pgnCollectionImportSummary(1, 1);
          if (locale.languageCode == 'en') {
            expect(summary, '1 game imported · 1 duplicate skipped');
          }
          for (
            var i = 0;
            i < 150 && find.text(summary).evaluate().isEmpty;
            i++
          ) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text(summary), findsOneWidget);
          await operation;
          await tester.pumpAndSettle();
          expect(summary, isNot(contains('#')));
          expect(find.text(summary), findsOneWidget);
          expect(
            find.byKey(const ValueKey('pgn-import-progress')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
    testWidgets(
      'invalid input closes progress and propagates the error without writes',
      (tester) async {
        ActiveSessionStore.setTestRepository(store);
        Object? error;
        Future<void>? operation;
        await importScreen(
          tester,
          label: 'Import',
          onTap: (context) {
            // An illegal move exercises native parsing and its no-write route.
            operation = PgnFiles.importText(context, '1. e5 *').then<void>(
              (_) {},
              onError: (Object e) {
                error = e;
              },
            );
          },
        );
        await tester.tap(find.text('Import'));
        await tester.pump();
        for (var i = 0; i < 100 && error == null; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        await operation;
        await tester.pumpAndSettle();
        expect(error, isFormatException);
        expect(find.byKey(const ValueKey('pgn-import-progress')), findsNothing);
        expect(await tester.runAsync(files), isEmpty);
      },
    );
  });
}
