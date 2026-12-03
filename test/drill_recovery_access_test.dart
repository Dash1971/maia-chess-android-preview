import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReasonStore extends EndgameDrillStore {
  Object? error;
  Map<String, dynamic>? data;
  @override
  Future<Map<String, dynamic>?> load() async {
    if (error != null) throw error!;
    return data;
  }

  @override
  Future<void> save(Map<String, Object?> value) async {
    data = Map<String, dynamic>.from(value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final setup in [false, true]) {
    testWidgets(
      '${setup ? 'unsupported setup' : 'known-tail'} drill recovery shows truthful feedback and keeps Retry/Start',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final store = _ReasonStore()
          ..error = setup
              ? const UnsupportedCastlingSetupException(recovered: true)
              : const SavedTreeConversionException(
                  FormatException('Known fixture'),
                  recovered: true,
                );
        final drill = EndgameDrillController(store: store);
        addTearDown(drill.dispose);
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EndgameDrillsPage(controller: drill),
          ),
        );
        await tester.pumpAndSettle();
        final strings = AppLocalizations.of(
          tester.element(find.byType(EndgameDrillsPage)),
        )!;
        expect(
          find.text(
            setup
                ? strings.invalidPosition
                : strings.savedPositionRecoveryLimited,
          ),
          findsOneWidget,
        );
        if (setup) {
          expect(find.text(strings.savedPositionRecoveryLimited), findsNothing);
        }
        final retry = find.byKey(const ValueKey('drill-storage-retry'));
        await tester.ensureVisible(retry);
        expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
        store.error = null;
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(drill.problem, isNull);
        final start = find.byKey(const ValueKey('start-drill'));
        await tester.ensureVisible(start);
        expect(tester.widget<FilledButton>(start).onPressed, isNotNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
  for (final next in [
    'null',
    'success',
    'unrelated failure',
    'future format',
  ]) {
    test('known-recovered drill reason clears after $next', () async {
      final store = _ReasonStore()
        ..error = const SavedTreeConversionException(
          FormatException('Known fixture'),
          recovered: true,
        );
      final drill = EndgameDrillController(store: store);
      addTearDown(drill.dispose);
      await drill.restore();
      expect(drill.recoveredCheckpoint, true);
      expect(drill.unsupportedCheckpoint, false);
      store.error = next == 'unrelated failure'
          ? const FileSystemException('Unrelated fixture')
          : next == 'future format'
          ? const UnsupportedSessionFormatException('drill', 99)
          : null;
      if (next == 'success') {
        store.data = {
          'version': 1,
          'type': 'endgame-drill',
          'config': const DrillConfig(kind: EndgameKind.queen).toJson(),
          'root': '7k/8/8/8/8/3Q4/8/4K3 w - - 0 1',
          'seedId': 'fixture',
          'playerWhite': true,
          'attemptId': 'drill-1-1',
          'startedAt': '2020-01-02T03:04:05.000Z',
          'remainingMillis': 30000,
          'timedOut': false,
          'moves': [],
          'recent': [],
        };
      }
      await drill.restore();
      expect(drill.recoveredCheckpoint, false);
      expect(drill.unsupportedCheckpoint, next == 'future format');
      expect(
        drill.problem,
        ['null', 'success'].contains(next) ? null : DrillProblem.storage,
      );
      if (next == 'success') expect(drill.hasAttempt, true);
    });
  }
  for (final name in ['sessions', 'endgame-drills']) {
    for (final suffix in ['', '.previous', '.pending']) {
      test('$name future$suffix is untouched and never recovered', () async {
        final root = await Directory.systemTemp.createTemp(
          'maia-two-root-future-',
        );
        addTearDown(() => root.delete(recursive: true));
        final directory = Directory('${root.path}/$name');
        await directory.create();
        final game = {
          'schema': 1,
          'type': 'game',
          'pgn': '1. e4 *',
          'variations': [
            {
              'basePly': 1,
              'baseFen': AnalysisSession.fromPgn('1. e4 *').positions.last,
              'sanMoves': ['Qh8'],
            },
          ],
        };
        final data = name == 'sessions'
            ? game
            : {
                'schema': 1,
                'version': 2,
                'type': 'endgame-drill',
                'game': game,
              };
        final envelope = {'version': 1, 'id': 'original-42', 'data': data};
        await File('${directory.path}/active.json')
            .writeAsString(jsonEncode(envelope));
        await File('${directory.path}/active.json$suffix').writeAsString(
          jsonEncode({
            ...envelope,
            'data': {...data, 'schema': 99},
          }),
        );
        final before = {
          for (final file in directory.listSync().whereType<File>())
            file.path: file.readAsBytesSync(),
        };
        await expectLater(
          SessionRepository(directory).load(),
          throwsA(isA<UnsupportedSessionFormatException>()),
        );
        expect(
          directory.listSync().map((e) => e.path).toSet(),
          before.keys.toSet(),
        );
        for (final entry in before.entries) {
          expect(File(entry.key).readAsBytesSync(), entry.value);
        }
      });
    }
  }
}
