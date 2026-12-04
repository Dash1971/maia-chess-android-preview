import 'fixtures/saved_game.dart';
import 'dart:convert';

import 'package:chessground/chessground.dart' as cg;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/launch_game.dart';
import 'fixtures/widget_actions.dart';
import 'unsafe_position_test.dart' show reportedBoard;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final engineCalls = <String>[];
  setUp(() {
    engineCalls.clear();
    SharedPreferences.setMockInitialValues({'sentinelSetting': 'keep'});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, (call) async {
          if (call.method == 'predict') engineCalls.add(call.method);
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(maiaEngineChannel, null);
  });

  for (final source in ['game', 'review', 'legacy']) {
    testWidgets(
      'startup archives $source once and waits for Recent selection',
      (tester) async {
        final game = {
          ...gameRecord(
            pgn: '[Date "2020.02.29"]\n\n1. e4 e5 *',
            white: 61000,
            black: 52000,
          ),
          'recentState': 'active',
          'clockPaused': false,
        };
        if (source == 'legacy') {
          await (await SharedPreferences.getInstance()).setString(
            'activeSessionV1',
            jsonEncode({'schema': 1, ...game}),
          );
        } else {
          await ActiveSessionStore.save(
            source == 'review'
                ? {
                    'type': 'review',
                    'activeGame': game,
                    'session': AnalysisSession.fromPgn('1. d4 *').toJson(),
                  }
                : game,
          );
        }
        for (var launch = 0; launch < 2; launch++) {
          await tester.pumpWidgetAndSettle(const MaiaChessApp());
          expect(find.byKey(const ValueKey('home-start-game')), findsOneWidget);
          expect(find.byType(cg.Chessboard), findsNothing);
          expect(engineCalls, isEmpty);
          expect(await loadActiveSession(), isNull);
          final saved = (await ActiveSessionStore.recent()).single;
          expect(saved.isIncomplete, isTrue);
          expect(saved.data['pgn'], game['pgn']);
          expect(saved.data['whiteMillis'], 61000);
          expect(saved.data['blackMillis'], 52000);
          expect(saved.data['clockPaused'], isTrue);
          expect(saved.history.playedOn, '2020-02-29');
          if (launch == 0) {
            await tester.pumpWidgetAndSettle(const SizedBox.shrink());
          }
        }
        await tester.openRecentGame();
        expect(find.byKey(const ValueKey('game-board')), findsOneWidget);
        expect(
          boardOf(tester).controller.fen,
          AnalysisSession.fromPgn('1. e4 e5 *').positions.last,
        );
        expect(
          (await SharedPreferences.getInstance()).getString('sentinelSetting'),
          'keep',
        );
        await tester.pumpWidgetAndSettle(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'startup drops an old Analysis checkpoint without opening its position',
    (tester) async {
      final saved = {
        'type': 'analysis',
        'session': AnalysisSession.start().toJson(),
        // This is rejected only if the user actually tries to open the position.
        'currentFen': '$reportedBoard w KQkq - 0 1',
      };
      await ActiveSessionStore.save(saved);
      await tester.pumpWidgetAndSettle(const MaiaChessApp());
      expect(find.byKey(const ValueKey('home-start-game')), findsOneWidget);
      expect(find.byType(AnalysisBoardPage), findsNothing);
      expect(await loadActiveSession(), isNull);
      expect(engineCalls, isEmpty);
      expect(await ActiveSessionStore.recent(), isEmpty);
      await tester.pumpWidgetAndSettle(const SizedBox.shrink());
    },
  );
}
