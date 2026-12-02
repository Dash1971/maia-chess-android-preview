import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'fixtures/launch_game.dart';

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
  testWidgets(
    'a recovered conversion failure reports once and permits start/save/reopen',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final directory = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('maia-recovery-flow-'),
      ))!;
      final repository = SessionRepository(directory);
      ActiveSessionStore.setTestRepository(repository);
      var exports = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(maiaEngineChannel, (call) async {
            if (call.method == 'saveRecoveryFiles') exports++;
            return null;
          });
      addTearDown(() async {
        ActiveSessionStore.setTestRepository(null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(maiaEngineChannel, null);
        await directory.delete(recursive: true);
      });
      const prose = 'ORIGINAL HUMAN PROSE NOT FOR DIAGNOSTICS';
      final original = jsonEncode({
        'version': 1,
        'id': 'original-42',
        'updatedAt': '2020-01-02T03:04:05Z',
        'data': {
          'schema': 1,
          'type': 'game',
          'pgn': '{ $prose } 1. e4 *',
          'variations': [
            {
              'basePly': 1,
              'baseFen': AnalysisSession.fromPgn('1. e4 *').positions.last,
              'sanMoves': ['Qh8'],
            },
          ],
        },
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
            .textContaining('Its original files are preserved.')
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
      expect(exports, 0);
      final recoveryFiles = Directory('${directory.path}/recovery')
          .listSync(recursive: true)
          .whereType<File>()
          .toList();
      final preserved = recoveryFiles.singleWhere(
        (f) => f.path.endsWith('/active.json'),
      );
      expect(preserved.readAsStringSync(), original);
      final originals = {
        for (final file in recoveryFiles) file.path: file.readAsBytesSync(),
      };
      String? diagnostics;
      unawaited(AppDiagnostics.report().then((value) => diagnostics = value));
      await waitFor(tester, () => diagnostics != null);
      expect(diagnostics, isNot(contains(prose)));
      await tester.tap(find.text('Export recovery files'));
      await tester.pumpAndSettle();
      expect(exports, 1);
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
        find.textContaining('Its original files are preserved.'),
        findsNothing,
      );
      expect(
        Directory('${directory.path}/recovery')
            .listSync(recursive: true)
            .whereType<File>()
            .length,
        recoveryFiles.length,
      );
      for (final entry in originals.entries) {
        expect(File(entry.key).readAsBytesSync(), entry.value);
      }
      await disposeGame(tester);
      var drained = false;
      unawaited(repository.hasCheckpoint().then((_) => drained = true));
      await waitFor(tester, () => drained);
    },
  );
  testWidgets('recovery still delivers a queued Android Open-with PGN', (
    tester,
  ) async {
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
      'version': 1,
      'id': 'incoming-original',
      'data': {
        'schema': 1,
        'type': 'game',
        'pgn': '1. e4 *',
        'variations': [
          {
            'basePly': 0,
            'baseFen': AnalysisSession.start().positions.first,
            'sanMoves': ['Qh8'],
          },
        ],
      },
    });
    await tester.runAsync(
      () => File('${directory.path}/active.json').writeAsString(original),
    );
    await tester.pumpWidget(const MaterialApp(home: GamePage()));
    await waitFor(
      tester,
      () => find.byType(AnalysisBoardPage).evaluate().isNotEmpty,
    );
    expect(pendingReads, greaterThanOrEqualTo(1));
    final analysis = tester.widget<AnalysisBoardPage>(
      find.byType(AnalysisBoardPage),
    );
    expect(analysis.initialSession.sanMoves, ['d4', 'd5']);
    final originalFile = Directory('${directory.path}/recovery')
        .listSync(recursive: true)
        .whereType<File>()
        .singleWhere((file) => file.path.endsWith('/active.json'));
    expect(originalFile.readAsStringSync(), original);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    var drained = false;
    unawaited(repository.hasCheckpoint().then((_) => drained = true));
    await waitFor(tester, () => drained);
  });
}
