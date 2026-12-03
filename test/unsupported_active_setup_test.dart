import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/launch_game.dart';
import 'endgame_drill_controller_test.dart'
    show FixedPositions, queenRoot, policy;
import 'saved_game_recovery_flow_test.dart' show waitFor;
import 'standard_castling_boundary_test.dart' show pgn, unsupported;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('unsupported-active-');
  });
  tearDown(() async => root.delete(recursive: true));

  Map<String, dynamic> game({bool valid = false}) => {
    'schema': 1,
    'type': 'game',
    'pgn': valid ? '1. e4 *' : pgn(unsupported.first),
    'whiteMillis': 1234,
    'blackMillis': 5678,
    'clockHistory': [
      [1234, 5678],
      null,
    ],
    'humanNote': 'Original payload stays unchanged',
  };
  Map<String, dynamic> envelope(Map data) => {
    'version': 1,
    'id': 'unsupported-42',
    'updatedAt': '2020-01-02T03:04:05Z',
    'gameHistory': {
      'version': 1,
      'playedOn': '2020-01-02',
      'startedAt': '2020-01-02T03:04:05.000Z',
    },
    'data': data,
  };

  for (final type in ['game', 'review', 'analysis', 'endgame-drill']) {
    test(
      'unsupported active $type releases its slot and retains only an ordinary game',
      () async {
        final originalGame = game();
        final data = switch (type) {
          'game' => originalGame,
          'review' => {
            'schema': 1,
            'type': type,
            'activeGame': originalGame,
            'session': {'pgn': pgn(unsupported.last)},
          },
          'analysis' => {
            'schema': 1,
            'type': type,
            'session': {'pgn': pgn(unsupported.first)},
          },
          _ => {
            'schema': 1,
            'type': type,
            'version': 2,
            'root': unsupported.first,
            'game': originalGame,
          },
        };
        final active = File('${root.path}/active.json');
        final original = envelope(data);
        await active.writeAsString(jsonEncode(original));
        final store = SessionRepository(root);
        await expectLater(
          store.load(),
          throwsA(isA<UnsupportedCastlingSetupException>()),
        );
        expect(
          (jsonDecode(await active.readAsString()) as Map)['data'],
          isNull,
        );
        expect(await SessionRepository(root).load(), isNull);
        final recent = await store.recent();
        if (type == 'game' || type == 'review') {
          final archived = File('${root.path}/games/unsupported-42.json');
          final saved = jsonDecode(await archived.readAsString()) as Map;
          expect(saved['data'], originalGame);
          expect(saved['updatedAt'], original['updatedAt']);
          expect(saved['gameHistory'], original['gameHistory']);
          expect(recent.single.id, 'unsupported-42');
          expect(recent.single.data, originalGame);
          await expectLater(
            store.open(recent.single.id),
            throwsA(isA<UnsupportedCastlingSetupException>()),
          );
          await expectLater(
            store.readPgnForExport(recent.single.id),
            throwsA(isA<UnsupportedCastlingSetupException>()),
          );
          expect(
            (jsonDecode(await active.readAsString()) as Map)['data'],
            isNull,
          );
        } else {
          expect(recent, isEmpty);
        }
        await store.startNew();
        await store.save(game(valid: true));
        expect((await store.load())!['pgn'], '1. e4 *');
      },
    );
  }

  for (final suffix in ['', '.previous', '.pending']) {
    test(
      'future generation $suffix blocks unsupported recovery without a write',
      () async {
        final active = File('${root.path}/active.json');
        await active.writeAsString(jsonEncode(envelope(game())));
        final future = File('${active.path}$suffix');
        await future.writeAsString(
          jsonEncode({...envelope(game()), 'version': 99}),
        );
        final before = {
          for (final f in root.listSync().whereType<File>())
            f.path: await f.readAsBytes(),
        };
        await expectLater(
          SessionRepository(root).load(),
          throwsA(isA<UnsupportedSessionFormatException>()),
        );
        for (final item in before.entries) {
          expect(await File(item.key).readAsBytes(), item.value);
        }
        expect(await Directory('${root.path}/games').exists(), false);
      },
    );
  }

  test(
    'archive failure leaves unsupported ordinary active bytes unchanged',
    () async {
      final active = File('${root.path}/active.json');
      final original = jsonEncode(envelope(game()));
      await active.writeAsString(original);
      await Directory('${root.path}/games/unsupported-42.json')
          .create(recursive: true);
      await expectLater(
        SessionRepository(root).load(),
        throwsA(isA<FileSystemException>()),
      );
      expect(await active.readAsString(), original);
    },
  );

  test('selected unsupported legacy preference is retained in Recent before removal', () async {
    final original = game();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('activeSessionV1', jsonEncode(original));
    final store = SessionRepository(root);
    await expectLater(
      ActiveSessionStore.restoreOrMigrate(store, prefs),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    expect(prefs.getString('activeSessionV1'), isNull);
    expect(await store.load(), isNull);
    final recent = (await store.recent()).single;
    expect(recent.data, original);
    await expectLater(
      store.open(recent.id),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    await store.save(game(valid: true));
    expect((await store.load())!['pgn'], '1. e4 *');
  });
  test('unsupported outer Review preserves its valid source game without substituting edits', () async {
    final source = game(valid: true);
    final original = envelope({
      'schema': 1,
      'type': 'review',
      'activeGame': source,
      'currentFen': unsupported.first,
      'session': {'pgn': '1. d4 d5 *'},
    });
    await File('${root.path}/active.json').writeAsString(jsonEncode(original));
    final store = SessionRepository(root);
    await expectLater(
      store.load(),
      throwsA(
        isA<UnsupportedCastlingSetupException>().having(
          (e) => e.recovered,
          'released',
          true,
        ),
      ),
    );
    final archived = jsonDecode(
      await File('${root.path}/games/unsupported-42.json').readAsString(),
    ) as Map;
    expect(archived['data'], source);
    expect(archived['gameHistory'], original['gameHistory']);
    expect(await store.open('unsupported-42'), source);
  });

  for (final suffix in ['.previous', '.pending']) {
    test(
      'an unselected unsupported $suffix does not block or mutate a valid selected game',
      () async {
        final active = File('${root.path}/active.json');
        await active.writeAsString(jsonEncode(envelope(game(valid: true))));
        final backup = File('${active.path}$suffix');
        await backup.writeAsString(jsonEncode(envelope(game())));
        final before = await active.readAsBytes(),
            old = await backup.readAsBytes();
        final store = SessionRepository(root);
        expect(await store.load(), game(valid: true));
        expect((await store.recent()).single.data, game(valid: true));
        expect(await active.readAsBytes(), before);
        expect(await backup.readAsBytes(), old);
      },
    );
    test(
      'selected unsupported previous fallback is retained when primary is ${suffix == '.previous' ? 'missing' : 'malformed'}',
      () async {
        final active = File('${root.path}/active.json');
        if (suffix == '.pending') await active.writeAsString('{malformed');
        await File('${active.path}.previous')
            .writeAsString(jsonEncode(envelope(game())));
        final store = SessionRepository(root);
        await expectLater(
          store.load(),
          throwsA(
            isA<UnsupportedCastlingSetupException>().having(
              (e) => e.recovered,
              'released',
              true,
            ),
          ),
        );
        expect(await store.load(), isNull);
        expect((await store.recent()).single.data, game());
      },
    );
  }

  for (final futurePreference in [false, true]) {
    test(
      'future ${futurePreference ? 'preference' : 'file'} wins over unsupported setup with no writes',
      () async {
        final data = game();
        final active = File('${root.path}/active.json');
        final original = jsonEncode(
          envelope(futurePreference ? data : {...data, 'schema': 99}),
        );
        await active.writeAsString(original);
        final prefs = await SharedPreferences.getInstance();
        final preference = jsonEncode(
          futurePreference ? {...data, 'schema': 99} : data,
        );
        await prefs.setString('activeSessionV1', preference);
        await expectLater(
          ActiveSessionStore.restoreOrMigrate(SessionRepository(root), prefs),
          throwsA(isA<UnsupportedSessionFormatException>()),
        );
        expect(await active.readAsString(), original);
        expect(prefs.getString('activeSessionV1'), preference);
        expect(await Directory('${root.path}/games').exists(), false);
      },
    );
  }

  test('a rejected archive stays listable without blocking another game or accepting fresh invalid input', () async {
    await File('${root.path}/active.json')
        .writeAsString(jsonEncode(envelope(game())));
    final store = SessionRepository(root);
    await expectLater(
      store.load(),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    await store.save(game(valid: true));
    final active = File('${root.path}/active.json');
    final before = await active.readAsBytes();
    final recent = await store.recent();
    expect(recent.length, 2);
    final valid = recent.singleWhere((entry) => entry.id != 'unsupported-42');
    expect(await store.readPgnForExport(valid.id), '1. e4 *');
    await expectLater(
      store.open('unsupported-42'),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    await expectLater(
      store.readPgnForExport('unsupported-42'),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    await expectLater(
      store.save({...game(valid: true), 'currentFen': unsupported.first}),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    expect(await active.readAsBytes(), before);
    expect(await store.open(valid.id), game(valid: true));
    final imported = await store.importCollection(
      await PgnCollection.parse('1. d4 *'),
    );
    expect(imported.imported, 1);
  });

  for (final future in [false, true]) {
    test(
      'drill preference ${future ? 'future version blocks' : 'known unsupported setup clears only its own slot'}',
      () async {
        final prefs = await SharedPreferences.getInstance();
        const normal = '{"schema":1,"type":"game","pgn":"1. e4 *"}';
        await prefs.setString('activeSessionV1', normal);
        final drill = {
          'schema': 1,
          'type': 'endgame-drill',
          'version': future ? 99 : 2,
          'root': unsupported.first,
          'game': game(),
        };
        final original = jsonEncode(drill);
        await prefs.setString('endgameDrillSessionV1', original);
        final store = EndgameDrillStore();
        await expectLater(
          store.load(),
          throwsA(
            future
                ? isA<UnsupportedSessionFormatException>()
                : isA<UnsupportedCastlingSetupException>().having(
                    (e) => e.recovered,
                    'released',
                    true,
                  ),
          ),
        );
        expect(
          prefs.getString('endgameDrillSessionV1'),
          future ? original : isNull,
        );
        expect(prefs.getString('activeSessionV1'), normal);
      },
    );
  }

  for (final incoming in [false, true]) {
    testWidgets(
      'rejected active setup ${incoming ? 'still delivers queued Open-with' : 'opens usable Home and starts a valid game'}',
      (tester) async {
        final store = SessionRepository(root);
        ActiveSessionStore.setTestRepository(store);
        var reads = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (incoming && call.method == 'getPendingPgn') {
                return reads++ == 0 ? '1. d4 d5 *' : null;
              }
              return null;
            });
        addTearDown(() {
          ActiveSessionStore.setTestRepository(null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, null);
        });
        await tester.runAsync(
          () =>
              File('${root.path}/active.json')
                  .writeAsString(jsonEncode(envelope(game()))),
        );
        await tester.pumpWidget(
          MaterialApp(home: GamePage(maiaEvaluator: ControlledMaia().call)),
        );
        await waitFor(
          tester,
          () => incoming
              ? find.byType(AnalysisBoardPage).evaluate().isNotEmpty
              : find
                        .textContaining(
                          'A saved position could not be restored.',
                        )
                        .evaluate()
                        .isNotEmpty &&
                    find
                        .byKey(const ValueKey('home-start-game'))
                        .evaluate()
                        .isNotEmpty,
        );
        if (incoming) {
          expect(
            tester
                .widget<AnalysisBoardPage>(find.byType(AnalysisBoardPage))
                .initialSession
                .sanMoves,
            ['d4', 'd5'],
          );
          expect(reads, greaterThan(0));
        } else {
          expect(
            find.textContaining('A saved position could not be restored.'),
            findsOneWidget,
          );
          expect(
            find.textContaining('Any available game is in Recent games'),
            findsOneWidget,
          );
          await tester.tap(find.byKey(const ValueKey('home-start-game')));
          await waitFor(
            tester,
            () =>
                find.byKey(const ValueKey('game-board')).evaluate().isNotEmpty,
          );
        }
        final original = jsonDecode(
          File('${root.path}/games/unsupported-42.json').readAsStringSync(),
        ) as Map;
        expect(original['data'], game());
        await disposeGame(tester);
        var drained = false;
        unawaited(store.hasCheckpoint().then((_) => drained = true));
        await waitFor(tester, () => drained);
      },
    );
  }
  test('a failed tombstone keeps the archived source and retries with one identity', () async {
    final active = File('${root.path}/active.json');
    final original = jsonEncode(envelope(game()));
    await active.writeAsString(original);
    final blocker = Directory('${active.path}.pending');
    await blocker.create();
    final store = SessionRepository(root);
    await expectLater(store.load(), throwsA(isA<FileSystemException>()));
    expect(await active.readAsString(), original);
    final archive = File('${root.path}/games/unsupported-42.json');
    expect((jsonDecode(await archive.readAsString()) as Map)['data'], game());
    await blocker.delete();
    await expectLater(
      SessionRepository(root).load(),
      throwsA(
        isA<UnsupportedCastlingSetupException>().having(
          (e) => e.recovered,
          'released',
          true,
        ),
      ),
    );
    expect(await SessionRepository(root).load(), isNull);
    expect(
      (await SessionRepository(root).recent()).single.id,
      'unsupported-42',
    );
    expect((jsonDecode(await archive.readAsString()) as Map)['data'], game());
  });

  test('legacy archive failure retains the preference until a durable retry succeeds', () async {
    final prefs = await SharedPreferences.getInstance();
    final original = jsonEncode(game());
    await prefs.setString('activeSessionV1', original);
    final blocker = File('${root.path}/games');
    await blocker.writeAsString('archive blocker');
    final store = SessionRepository(root);
    await expectLater(
      ActiveSessionStore.restoreOrMigrate(store, prefs),
      throwsA(isA<FileSystemException>()),
    );
    expect(prefs.getString('activeSessionV1'), original);
    expect(
      (jsonDecode(await File('${root.path}/active.json').readAsString())
          as Map)['data'],
      game(),
    );
    await blocker.delete();
    await expectLater(
      ActiveSessionStore.restoreOrMigrate(store, prefs),
      throwsA(
        isA<UnsupportedCastlingSetupException>().having(
          (e) => e.recovered,
          'released',
          true,
        ),
      ),
    );
    expect(prefs.getString('activeSessionV1'), isNull);
    expect((await store.recent()).single.data, game());
    expect(await store.load(), isNull);
  });
  for (final review in [false, true]) {
    test(
      'a production active ${review ? 'Review source' : 'game'} becomes visible paused Recent history',
      () async {
        final source = {
          ...game(),
          'recentState': 'active',
          'clockPaused': false,
        };
        final data = review
            ? {
                'schema': 1,
                'type': 'review',
                'activeGame': source,
                'session': {'pgn': pgn(unsupported.last)},
              }
            : source;
        final original = envelope(data);
        await File('${root.path}/active.json')
            .writeAsString(jsonEncode(original));
        final store = SessionRepository(root);
        await expectLater(
          store.load(),
          throwsA(isA<UnsupportedCastlingSetupException>()),
        );
        final expected = {
          ...source,
          'recentState': 'incomplete',
          'clockPaused': true,
        };
        final archived = jsonDecode(
          await File('${root.path}/games/unsupported-42.json').readAsString(),
        ) as Map;
        expect(archived['data'], expected);
        expect(archived['gameHistory'], original['gameHistory']);
        expect(archived['updatedAt'], original['updatedAt']);
        final recent = (await store.recent()).single;
        expect(recent.id, original['id']);
        expect(recent.data, expected);
        expect(recent.isIncomplete, true);
        await expectLater(
          store.open(recent.id),
          throwsA(isA<UnsupportedCastlingSetupException>()),
        );
        await expectLater(
          store.readPgnForExport(recent.id),
          throwsA(isA<UnsupportedCastlingSetupException>()),
        );
      },
    );
  }
  for (final future in [false, true]) {
    test(
      'standalone Analysis preference ${future ? 'future format stays protected' : 'known unsupported setup releases only checkpoint progress'}',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(maiaPlayEloPreferenceKey, 1900);
        final original = jsonEncode({
          'schema': future ? 99 : 1,
          'type': 'analysis',
          'session': {'pgn': pgn(unsupported.first)},
        });
        await prefs.setString('activeSessionV1', original);
        await expectLater(
          ActiveSessionStore.load(),
          throwsA(
            future
                ? isA<UnsupportedSessionFormatException>()
                : isA<UnsupportedCastlingSetupException>().having(
                    (e) => e.recovered,
                    'released',
                    true,
                  ),
          ),
        );
        expect(prefs.getString('activeSessionV1'), future ? original : isNull);
        expect(prefs.getInt(maiaPlayEloPreferenceKey), 1900);
      },
    );
  }

  test(
    'drill file recovery does not alter the separate ordinary game',
    () async {
      final normal = SessionRepository(Directory('${root.path}/sessions'));
      await normal.save(game(valid: true));
      final original = await File('${normal.directory.path}/active.json')
          .readAsBytes();
      final directory = Directory('${root.path}/endgame-drills');
      await directory.create();
      await File('${directory.path}/active.json').writeAsString(
        jsonEncode(
          envelope({
            'schema': 1,
            'type': 'endgame-drill',
            'version': 2,
            'root': unsupported.first,
            'game': game(),
          }),
        ),
      );
      final drills = EndgameDrillStore(
        repository: SessionRepository(directory),
      );
      await expectLater(
        drills.load(),
        throwsA(
          isA<UnsupportedCastlingSetupException>().having(
            (e) => e.recovered,
            'released',
            true,
          ),
        ),
      );
      expect(await drills.load(), isNull);
      expect(
        await File('${normal.directory.path}/active.json').readAsBytes(),
        original,
      );
      expect(await normal.load(), game(valid: true));
    },
  );

  test(
    'future archive destination prevents unsupported active release',
    () async {
      final active = File('${root.path}/active.json');
      final original = jsonEncode(envelope(game()));
      await active.writeAsString(original);
      final archive = File('${root.path}/games/unsupported-42.json.pending');
      await archive.parent.create();
      final future = jsonEncode({...envelope(game()), 'version': 99});
      await archive.writeAsString(future);
      await expectLater(
        SessionRepository(root).load(),
        throwsA(isA<UnsupportedSessionFormatException>()),
      );
      expect(await active.readAsString(), original);
      expect(await archive.readAsString(), future);
      expect(
        await File('${root.path}/games/unsupported-42.json').exists(),
        false,
      );
    },
  );
  for (final review in [false, true]) {
    test(
      'an unknown ordinary ${review ? 'Review source' : 'game'} archive state cannot clear the active original',
      () async {
        final source = {...game(), 'recentState': 'unknown-state'};
        final data = review
            ? {
                'schema': 1,
                'type': 'review',
                'activeGame': source,
                'session': {'pgn': pgn(unsupported.last)},
              }
            : source;
        final active = File('${root.path}/active.json');
        final original = jsonEncode(envelope(data));
        await active.writeAsString(original);
        await expectLater(
          SessionRepository(root).load(),
          throwsA(isA<FormatException>()),
        );
        expect(await active.readAsString(), original);
        expect(await Directory('${root.path}/games').exists(), false);
      },
    );
  }
  Map<String, dynamic> unknownRecord(String kind) {
    final source = {...game()}..remove('type');
    if (!kind.endsWith('missing')) source['type'] = 'unrecognized-source';
    if (kind.startsWith('review')) {
      return {
        'schema': 1,
        'type': 'review',
        'activeGame': source,
        'session': {'pgn': '1. d4 *'},
      };
    }
    if (kind.startsWith('drill')) {
      return {
        'schema': 1,
        'type': 'endgame-drill',
        'version': 2,
        'root': unsupported.first,
        'game': source,
      };
    }
    return source;
  }

  for (final kind in [
    'root-missing',
    'root-unknown',
    'review-missing',
    'review-unknown',
    'drill-missing',
    'drill-unknown',
  ]) {
    test('unknown $kind recovery preserves original active bytes', () async {
      final active = File('${root.path}/active.json');
      final original = jsonEncode(envelope(unknownRecord(kind)));
      await active.writeAsString(original);
      Object? failure;
      try {
        await SessionRepository(root).load();
      } catch (error) {
        failure = error;
      }
      expect(await active.readAsString(), original);
      expect(failure, isA<UnsupportedSessionFormatException>());
      expect(await Directory('${root.path}/games').exists(), false);
    });
    test(
      'unknown $kind legacy recovery preserves preference without staging files',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final original = jsonEncode(unknownRecord(kind));
        await prefs.setString('activeSessionV1', original);
        Object? failure;
        try {
          await ActiveSessionStore.restoreOrMigrate(
            SessionRepository(root),
            prefs,
          );
        } catch (error) {
          failure = error;
        }
        expect(prefs.getString('activeSessionV1'), original);
        expect(await root.list().toList(), isEmpty);
        expect(failure, isA<UnsupportedSessionFormatException>());
      },
    );
    test(
      'unknown $kind drill preference blocks actual Start without overwrite',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final original = jsonEncode(unknownRecord(kind));
        await prefs.setString('endgameDrillSessionV1', original);
        final controller = EndgameDrillController(
          store: EndgameDrillStore(),
          positions: FixedPositions(),
          evaluator: (_, _) async => policy(),
        );
        addTearDown(controller.dispose);
        await controller.restore();
        final started = await controller.newPosition(
          const DrillConfig(kind: EndgameKind.queen),
        );
        expect(prefs.getString('endgameDrillSessionV1'), original);
        expect(controller.unsupportedCheckpoint, true);
        expect(started, false);
      },
    );
  }

  for (final operation in ['startNew', 'open', 'childReturn']) {
    test(
      'default $operation cannot skip an unsupported unknown active record',
      () async {
        final store = SessionRepository(root);
        await store.save(game(valid: true));
        final restore = await store.preserveCheckpoint();
        final active = File('${root.path}/active.json');
        final original = jsonEncode(envelope(unknownRecord('root-unknown')));
        await active.writeAsString(original);
        final safe = File('${root.path}/games/safe.json');
        await safe.parent.create();
        await safe.writeAsString(
          jsonEncode({...envelope(game(valid: true)), 'id': 'safe'}),
        );
        Object? failure;
        try {
          if (operation == 'startNew') {
            await store.startNew();
          } else if (operation == 'open') {
            await store.open('safe');
          } else {
            await restore();
          }
        } catch (error) {
          failure = error;
        }
        expect(await active.readAsString(), original);
        expect(failure, isA<UnsupportedCastlingSetupException>());
      },
    );
  }

  test(
    'cached ordinary source cannot overwrite unsupported current disk data',
    () async {
      final store = SessionRepository(root);
      await store.save(game(valid: true));
      final active = File('${root.path}/active.json');
      final original = jsonEncode(envelope(unknownRecord('root-unknown')));
      await active.writeAsString(original);
      Object? failure;
      try {
        await store.save(game(valid: true));
      } catch (error) {
        failure = error;
      }
      expect(await active.readAsString(), original);
      expect(failure, isA<UnsupportedCastlingSetupException>());
    },
  );

  for (final preference in [false, true]) {
    test(
      'unknown parent with a known failed descriptor child stays preserved (${preference ? 'preference' : 'file'})',
      () async {
        final failed = {
          ...game(valid: true),
          'variations': [
            {
              'basePly': 0,
              'baseFen': AnalysisSession.start().positions.first,
              'sanMoves': ['Qh8'],
            },
          ],
        };
        final data = {
          'schema': 1,
          'type': 'unrecognized-parent',
          'game': failed,
        };
        final prefs = await SharedPreferences.getInstance();
        final active = File('${root.path}/active.json');
        final original = jsonEncode(preference ? data : envelope(data));
        if (preference) {
          await prefs.setString('activeSessionV1', original);
        } else {
          await active.writeAsString(original);
        }
        Object? failure;
        try {
          if (preference) {
            await ActiveSessionStore.restoreOrMigrate(
              SessionRepository(root),
              prefs,
            );
          } else {
            await SessionRepository(root).load();
          }
        } catch (error) {
          failure = error;
        }
        expect(
          preference
              ? prefs.getString('activeSessionV1')
              : await active.readAsString(),
          original,
        );
        expect(failure, isA<UnsupportedSessionFormatException>());
        if (preference) expect(await active.exists(), false);
      },
    );
  }

  test(
    'benign opaque repository records remain valid without strict global kinds',
    () async {
      const opaque = {
        'schema': 1,
        'type': 'opaque',
        'note': 'Valid generic payload',
      };
      final store = SessionRepository(root);
      await store.save(opaque);
      expect(await store.load(), opaque);
      await store.startNew();
      expect(await store.load(), isNull);
    },
  );

  for (final version in [1, 3]) {
    test(
      'known unsupported drill v$version releases its own slot without requiring a v1 game',
      () async {
        final data = {
          'schema': 1,
          'type': 'endgame-drill',
          'version': version,
          'root': unsupported.first,
          if (version == 3) 'game': game(),
        };
        await File('${root.path}/active.json')
            .writeAsString(jsonEncode(envelope(data)));
        final store = SessionRepository(root);
        await expectLater(
          store.load(),
          throwsA(
            isA<UnsupportedCastlingSetupException>().having(
              (e) => e.recovered,
              'released',
              true,
            ),
          ),
        );
        expect(await store.load(), isNull);
        expect(await store.recent(), isEmpty);
      },
    );
  }
  for (final recovered in [false, true]) {
    test(
      'known drill v1 preference ${recovered ? 'recovers then allows Start' : 'restores without an embedded game'}',
      () async {
        final prefs = await SharedPreferences.getInstance();
        final ordinary = jsonEncode(game(valid: true));
        await prefs.setString('activeSessionV1', ordinary);
        await prefs.setInt(maiaPlayEloPreferenceKey, 1900);
        await prefs.setString(
          'endgameDrillSessionV1',
          jsonEncode({
            'schema': 1,
            'version': 1,
            'type': 'endgame-drill',
            'config': const DrillConfig(kind: EndgameKind.queen).toJson(),
            'root': recovered ? unsupported.first : queenRoot,
            'seedId': 'fixture',
            'playerWhite': true,
            'attemptId': 'drill-1-1',
            'startedAt': '2020-01-02T03:04:05.000Z',
            'remainingMillis': 30000,
            'timedOut': false,
            'moves': [],
            'recent': [],
          }),
        );
        final controller = EndgameDrillController(
          store: EndgameDrillStore(),
          positions: FixedPositions(),
          evaluator: (_, _) async => policy(),
        );
        addTearDown(controller.dispose);
        await controller.restore();
        expect(controller.unsupportedCheckpoint, false);
        expect(controller.recoveredCheckpoint, recovered);
        if (recovered) {
          expect(prefs.getString('endgameDrillSessionV1'), isNull);
        } else {
          expect(controller.hasAttempt, true);
          expect(controller.start!.fen, queenRoot);
        }
        expect(
          await controller.newPosition(
            const DrillConfig(kind: EndgameKind.queen),
          ),
          true,
        );
        expect(prefs.getString('endgameDrillSessionV1'), isNotNull);
        expect(prefs.getString('activeSessionV1'), ordinary);
        expect(prefs.getInt(maiaPlayEloPreferenceKey), 1900);
      },
    );
  }
  for (final version in [2, 3]) {
    for (final explicitNull in [false, true]) {
      for (final preference in [false, true]) {
        test(
          'drill v$version ${explicitNull ? 'null' : 'missing'} source stays held (${preference ? 'preference Start' : 'file'})',
          () async {
            final data = {
              'schema': 1,
              'type': 'endgame-drill',
              'version': version,
              'root': unsupported.first,
              if (explicitNull) 'game': null,
            };
            final original = jsonEncode(preference ? data : envelope(data));
            if (preference) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('endgameDrillSessionV1', original);
              final controller = EndgameDrillController(
                store: EndgameDrillStore(),
                positions: FixedPositions(),
                evaluator: (_, _) async => policy(),
              );
              addTearDown(controller.dispose);
              await controller.restore();
              final started = await controller.newPosition(
                const DrillConfig(kind: EndgameKind.queen),
              );
              expect(prefs.getString('endgameDrillSessionV1'), original);
              expect(controller.unsupportedCheckpoint, true);
              expect(started, false);
            } else {
              final active = File('${root.path}/active.json');
              await active.writeAsString(original);
              Object? failure;
              try {
                await SessionRepository(root).load();
              } catch (error) {
                failure = error;
              }
              expect(await active.readAsString(), original);
              expect(failure, isA<UnsupportedSessionFormatException>());
            }
          },
        );
      }
    }
  }
}
