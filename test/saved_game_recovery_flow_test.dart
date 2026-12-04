import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'fixtures/recovery_scenarios.dart' as recovery;

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'fixtures/launch_game.dart';
import 'fixtures/pump_io.dart';

Future<void> waitFor(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 400 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(ready(), true, reason: 'repository/UI operation did not complete');
  await tester.pumpAndSettle();
}

void main() {
  setUp(
    () => PackageInfo.setMockInitialValues(
      appName: 'Test',
      packageName: 'test.maia',
      version: 'test',
      buildNumber: '1',
      buildSignature: '',
    ),
  );
  for (final cause in ['tail', 'setup']) {
    testWidgets('recovered $cause reports once and permits start/save/reopen', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('maia-recovery-flow-'),
      ))!;
      final repository = SessionRepository(directory);
      ActiveSessionStore.setTestRepository(repository);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(maiaEngineChannel, (call) async {
            return null;
          });
      addTearDown(() async {
        ActiveSessionStore.setTestRepository(null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, null);
        await directory.delete(recursive: true);
      });
      const prose = 'ORIGINAL HUMAN PROSE NOT FOR DIAGNOSTICS';
      final source = recovery.game(cause);
      source['pgn'] = (source['pgn'] as String).replaceFirst(
        '\n\n',
        '\n\n{$prose} ',
      );
      final original = jsonEncode({
        ...recovery.envelope(source),
        'id': 'original-42',
      });
      await tester.runAsync(
        () => File('${directory.path}/active.json').writeAsString(original),
      );
      final maia = ControlledMaia();
      await tester.pumpWidget(
        MaterialApp(home: GamePage(maiaEvaluator: maia.call)),
      );
      await waitFor(
        tester,
        () => find
            .textContaining('Any available game is in Recent games')
            .evaluate()
            .isNotEmpty,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('home-start-game')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const ValueKey('home-analysis-board')),
            )
            .onPressed,
        isNotNull,
      );
      final archive = File('${directory.path}/games/original-42.json');
      final archived = jsonDecode(archive.readAsStringSync()) as Map;
      expect(archived['id'], 'original-42');
      expect(archived['data'], (jsonDecode(original) as Map)['data']);
      final archiveBefore = archive.readAsBytesSync();
      String? diagnostics;
      unawaited(AppDiagnostics.report().then((value) => diagnostics = value));
      await waitFor(tester, () => diagnostics != null);
      expect(diagnostics, isNot(contains(prose)));
      await tester.tap(find.byKey(const ValueKey('home-start-game')));
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('game-board')).evaluate().isNotEmpty,
      );
      await waitFor(tester, () {
        try {
          final envelope = jsonDecode(
            File('${directory.path}/active.json').readAsStringSync(),
          ) as Map;
          return (envelope['data'] as Map?)?['clockPaused'] == false;
        } on FileSystemException {
          return false;
        }
      });
      boardOf(tester).onMove!(dc.NormalMove.fromUci('e2e4'));
      await waitFor(
        tester,
        () =>
            boardOf(tester).controller.fen ==
            AnalysisSession.fromPgn('1. e4 *').positions.last,
      );
      Map<String, dynamic>? saved;
      unawaited(repository.load().then((value) => saved = value));
      await waitFor(tester, () => saved != null);
      expect(AnalysisSession.fromPgn(saved!['pgn'] as String).sanMoves, ['e4']);
      await disposeGame(tester);
      await tester.pumpWidget(
        MaterialApp(home: GamePage(maiaEvaluator: ControlledMaia().call)),
      );
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('game-board')).evaluate().isNotEmpty,
      );
      expect(
        boardOf(tester).controller.fen,
        AnalysisSession.fromPgn('1. e4 *').positions.last,
      );
      expect(
        find.textContaining('Any available game is in Recent games'),
        findsNothing,
      );
      expect(archive.readAsBytesSync(), archiveBefore);
      await disposeGame(tester);
      var drained = false;
      unawaited(repository.hasCheckpoint().then((_) => drained = true));
      await waitFor(tester, () => drained);
    });
    testWidgets(
      '$cause recovery still delivers a queued Android Open-with PGN',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final directory = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('maia-recovery-incoming-'),
        ))!;
        final repository = SessionRepository(directory);
        ActiveSessionStore.setTestRepository(repository);
        var pendingReads = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, (call) async {
              if (call.method == 'getPendingPgn') {
                return pendingReads++ == 0 ? '1. d4 d5 *' : null;
              }
              return null;
            });
        addTearDown(() async {
          ActiveSessionStore.setTestRepository(null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(maiaEngineChannel, null);
          await directory.delete(recursive: true);
        });
        final original = jsonEncode({
          ...recovery.envelope(recovery.game(cause)),
          'id': 'incoming-original',
        });
        await tester.runAsync(
          () => File('${directory.path}/active.json').writeAsString(original),
        );
        await tester.pumpWidget(const MaterialApp(home: GamePage()));
        await waitFor(
          tester,
          () => find
              .text('Import 1 game into Recent games?')
              .evaluate()
              .isNotEmpty,
        );
        expect(pendingReads, greaterThanOrEqualTo(1));
        final beforeImport = await pumpIo(tester, repository.recent);
        expect(
          beforeImport.where((game) => game.data['importedPgn'] == true),
          isEmpty,
        );
        await tester.tap(find.widgetWithText(TextButton, 'Import'));
        await waitFor(
          tester,
          () =>
              find.text('1 game added to Recent games.').evaluate().isNotEmpty,
        );
        expect(find.byType(AnalysisBoardPage), findsNothing);
        final imported = (await pumpIo(
          tester,
          repository.recent,
        )).where((game) => game.data['importedPgn'] == true).single;
        expect(
          AnalysisSession.fromPgn(imported.data['pgn'] as String).sanMoves,
          ['d4', 'd5'],
        );
        final archived = jsonDecode(
          File('${directory.path}/games/incoming-original.json')
              .readAsStringSync(),
        ) as Map;
        expect(archived['data'], (jsonDecode(original) as Map)['data']);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        var drained = false;
        unawaited(repository.hasCheckpoint().then((_) => drained = true));
        await waitFor(tester, () => drained);
      },
    );
  }
}
