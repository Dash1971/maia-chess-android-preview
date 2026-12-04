import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'unsafe_position_test.dart' show reportedBoard;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var previousCrash = false;
  var previousUpdate = false;
  setUp(() {
    previousCrash = false;
    previousUpdate = false;
    SharedPreferences.setMockInitialValues({
      maiaPlayEloPreferenceKey: 1700,
      'sentinelSetting': 'keep',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          maiaEngineChannel,
          (call) async => switch (call.method) {
            'previousProcessFailed' => previousCrash,
            'previousProcessUpdated' => previousUpdate,
            _ => null,
          },
        );
  });
  tearDown(() {
    ActiveSessionStore.setTestRepository(null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  test('interrupted auto-restore stays blocked; normal background and explicit new session reset it', () async {
    expect(await ActiveSessionStore.beginAutomaticRestore(), isTrue);
    // A widget recreation within this process is not a crash.
    expect(await ActiveSessionStore.beginAutomaticRestore(), isTrue);
    // Simulate process death: a marker belonging to another process.
    await (await SharedPreferences.getInstance()).setString(
      'sessionRestorePendingV1',
      'previous-process',
    );
    expect(await ActiveSessionStore.beginAutomaticRestore(), isFalse);
    await ActiveSessionStore.finishAutomaticRestore();
    expect(await ActiveSessionStore.beginAutomaticRestore(), isFalse);
    await ActiveSessionStore.startNew();
    expect(await ActiveSessionStore.beginAutomaticRestore(), isTrue);
    await ActiveSessionStore.finishAutomaticRestore();
    expect(await ActiveSessionStore.beginAutomaticRestore(), isTrue);
  });

  for (final (crash, update, blocked, missing, allowed) in [
    (false, true, false, false, true),
    (true, true, false, false, false),
    (false, false, false, false, false),
    (false, true, true, false, false),
    (false, false, false, true, false),
  ]) {
    test(
      'stale restore marker: crash=$crash update=$update blocked=$blocked missing=$missing',
      () async {
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString('sessionRestorePendingV1', 'old-process');
        if (blocked) await ActiveSessionStore.blockAutomaticRestore();
        previousCrash = crash;
        previousUpdate = update;
        if (missing) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, (call) async {
                if (call.method == 'previousProcessUpdated') {
                  throw MissingPluginException();
                }
                return false;
              });
        }
        expect(await ActiveSessionStore.beginAutomaticRestore(), allowed);
        expect(await ActiveSessionStore.automaticRestoreBlocked, !allowed);
        if (allowed) {
          await ActiveSessionStore.finishAutomaticRestore();
          previousUpdate = false;
          expect(await ActiveSessionStore.beginAutomaticRestore(), true);
        }
      },
    );
  }

  test(
    'update fallback receives the old marker time in milliseconds',
    () async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
        'sessionRestorePendingV1',
        '1796083200123456:previous-process',
      );
      Object? arguments;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(maiaEngineChannel, (call) async {
            if (call.method == 'previousProcessUpdated') {
              arguments = call.arguments;
              return true;
            }
            return false;
          });
      expect(await ActiveSessionStore.beginAutomaticRestore(), true);
      expect(arguments, {'restoreStartedAtMs': 1796083200123});
      expect(await ActiveSessionStore.automaticRestoreBlocked, false);
    },
  );

  for (final alreadyBlocked in [false, true]) {
    testWidgets('crash notice only on first blocking launch: $alreadyBlocked', (
      tester,
    ) async {
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('maia-crash-notice-'),
      ))!;
      addTearDown(() => directory.delete(recursive: true));
      final store = SessionRepository.forTesting(directory);
      ActiveSessionStore.setTestRepository(store);
      await tester.runAsync(() async {
        await store.save({'type': 'game', 'pgn': '1. e4 *'});
        final preferences = await SharedPreferences.getInstance();
        await preferences.setString('sessionRestorePendingV1', 'old-process');
        if (alreadyBlocked) await ActiveSessionStore.blockAutomaticRestore();
      });
      await tester.pumpWidget(const MaiaChessApp());
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(
        find.textContaining('Mobile Maia opened Home'),
        alreadyBlocked ? findsNothing : findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  for (final openAnotherGame in [false, true]) {
    test(
      'interrupted game can be recovered after selecting another game: $openAnotherGame',
      () async {
        final dir = await Directory.systemTemp.createTemp('maia-interrupted-');
        addTearDown(() => dir.delete(recursive: true));
        final store = SessionRepository(dir);
        ActiveSessionStore.setTestRepository(store);
        await store.save({'type': 'game', 'pgn': '1. d4 *'});
        final other = (await store.recent()).single;
        final start = DateTime.utc(2026, 11, 1);
        await store.startNew(gameStartedAt: start);
        const game = {
          'type': 'game',
          'recentState': 'active',
          'pgn': '1. e4 e5 *',
          'clockPaused': false,
          'whiteMillis': 61000,
          'blackMillis': 52000,
        };
        await store.save({'type': 'review', 'activeGame': game});
        expect(await ActiveSessionStore.recent(), hasLength(1));
        previousCrash = true;
        expect(await ActiveSessionStore.beginAutomaticRestore(), isFalse);
        final recovered = (await ActiveSessionStore.recent()).singleWhere(
          (g) => g.id != other.id,
        );
        expect(recovered.history.startedAt, start);
        expect(recovered.isIncomplete, isTrue);
        expect(
          await ActiveSessionStore.readPgnForExport(recovered.id),
          game['pgn'],
        );
        expect((await store.load())!['type'], 'review');
        if (openAnotherGame) await ActiveSessionStore.open(other.id);
        expect(await ActiveSessionStore.open(recovered.id), {
          ...game,
          'recentState': 'incomplete',
          'clockPaused': true,
        });
        expect(await ActiveSessionStore.recent(), hasLength(2));
      },
    );
  }

  for (final source in [
    'native-crash',
    'interrupted-restore',
    'invalid-pgn',
    'invalid-current-fen',
    'invalid-review',
    'invalid-variation',
    'invalid-game',
  ]) {
    testWidgets(
      'Home recovery keeps games/settings and applies failed-checkpoint policy: $source',
      (tester) async {
        final directory = await tester.runAsync(
          () => Directory.systemTemp.createTemp('maia-crash-recovery-'),
        );
        final store = (await tester.runAsync(
          () async => SessionRepository(directory!),
        ))!;
        ActiveSessionStore.setTestRepository(store);
        addTearDown(() async {
          await directory!.delete(recursive: true);
        });
        final good = AnalysisSession.fromPgn('1. f3 e5 2. g4 Qh4# 0-1');
        final saved = <String, Object?>{
          'type': source == 'invalid-review'
              ? 'review'
              : source == 'invalid-game'
              ? 'game'
              : 'analysis',
          if (source == 'invalid-game')
            'pgn': '[SetUp "1"]\n[FEN "$reportedBoard w KQkq - 0 1"]\n\n*',
          if (source == 'invalid-review')
            'activeGame': {'type': 'game', 'pgn': good.pgn},
          if (source == 'invalid-variation')
            'variations': [
              {
                'basePly': 0,
                'baseFen': '$reportedBoard w KQkq - 0 1',
                'sanMoves': <String>[],
              },
            ],
          'session': source == 'invalid-pgn'
              ? {'pgn': '[SetUp "1"]\n[FEN "$reportedBoard w KQkq - 0 1"]\n\n*'}
              : good.toJson(),
          'currentFen':
              ['invalid-current-fen', 'invalid-review'].contains(source)
              ? '$reportedBoard w KQkq - 0 1'
              : good.positions.last,
        };
        late String archiveBefore;
        late String checkpointBefore;
        await tester.runAsync(() async {
          await ActiveSessionStore.save({'type': 'game', 'pgn': good.pgn});
          await ActiveSessionStore.startNew();
          await ActiveSessionStore.save(saved);
          archiveBefore = jsonEncode(
            (await store.recent()).map((e) => [e.id, e.data]).toList(),
          );
          if (source == 'invalid-variation') {
            checkpointBefore = await File('${directory!.path}/active.json')
                .readAsString();
            await expectLater(
              store.load(),
              throwsA(
                isA<SavedTreeConversionException>().having(
                  (error) => error.recovered,
                  'preserved recovery',
                  true,
                ),
              ),
            );
            expect(
              await store.load(),
              isNull,
            ); // Accepted loss of failed standalone Analysis.
          } else {
            checkpointBefore = jsonEncode(await store.load());
          }
        });
        previousCrash = source == 'native-crash';
        if (source == 'interrupted-restore') {
          await (await SharedPreferences.getInstance()).setString(
            'sessionRestorePendingV1',
            'previous-process',
          );
        }
        for (var restart = 0; restart < 2; restart++) {
          await tester.pumpWidget(const MaiaChessApp());
          // Real filesystem work must run outside the widget fake clock.
          for (var i = 0; i < 15; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(find.text('Play'), findsOneWidget);
          expect(find.byType(AnalysisBoardPage), findsNothing);
          expect(find.byType(ReviewPage), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        }
        await tester.runAsync(() async {
          if (source == 'invalid-variation') {
            expect(await SessionRepository(directory!).load(), isNull);
          } else {
            expect(
              jsonEncode(await SessionRepository(directory!).load()),
              checkpointBefore,
            );
          }
          expect(
            jsonEncode(
              (await SessionRepository(
                directory,
              ).recent()).map((e) => [e.id, e.data]).toList(),
            ),
            archiveBefore,
          );
        });
        final preferences = await SharedPreferences.getInstance();
        expect(preferences.getString('sentinelSetting'), 'keep');
        expect(preferences.getInt(maiaPlayEloPreferenceKey), 1700);
        // Explicitly opening an unaffected saved game remains possible.
        await tester.runAsync(() async {
          final reopened = SessionRepository(directory!);
          ActiveSessionStore.setTestRepository(reopened);
          final game = (await reopened.recent()).firstWhere(
            (e) => e.data['type'] == 'game' && e.data['pgn'] == good.pgn,
          );
          expect((await ActiveSessionStore.open(game.id))!['pgn'], good.pgn);
        });
        previousCrash = false;
        expect(await ActiveSessionStore.beginAutomaticRestore(), isTrue);
      },
    );
  }
}
