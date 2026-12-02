import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';
import 'package:maia_chess/main.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'saved_game_recovery_flow_test.dart' show waitFor;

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
          recoveryId: 'verified-fixture',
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

  for (final (view, locale, size, scale) in [
    ('Home Settings export', const Locale('en'), const Size(800, 600), 1.0),
    for (final code in ['en', 'de', 'fr', 'ru'])
      for (final size in [const Size(320, 640), const Size(640, 320)])
        ('drill recovery warning', Locale(code), size, 2.0),
  ]) {
    testWidgets('nested drill conversion exposes $view $locale $size $scale', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
        appName: 'Test',
        packageName: 'test.maia',
        version: 'test',
        buildNumber: '1',
        buildSignature: '',
      );
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('maia-drill-recovery-access-'),
      ))!;
      final ordinary = SessionRepository(Directory('${root.path}/sessions'));
      final drills = Directory('${root.path}/endgame-drills');
      await tester.runAsync(() async {
        await ordinary.directory.create();
        await File(
          '${ordinary.directory.path}/active.json',
        ).writeAsString(jsonEncode({'version': 1, 'id': 'none', 'data': null}));
        await drills.create();
      });
      final original = jsonEncode({
        'version': 1,
        'id': 'drill-original-42',
        'updatedAt': '2020-01-02T03:04:05Z',
        'data': {
          'schema': 1,
          'version': 2,
          'type': 'endgame-drill',
          'config': const DrillConfig(kind: EndgameKind.queen).toJson(),
          'game': {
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
          },
        },
      });
      final originals = <String, List<int>>{
        'active.json': utf8.encode(original),
        'active.json.previous': utf8.encode('malformed previous original'),
        'active.json.pending': [0xe2, 0x82],
      };
      await tester.runAsync(() async {
        for (final entry in originals.entries) {
          await File('${drills.path}/${entry.key}').writeAsBytes(entry.value);
        }
      });
      final normalBefore = File('${ordinary.directory.path}/active.json')
          .readAsBytesSync();
      ActiveSessionStore.setTestRepository(ordinary);
      var exports = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(maiaEngineChannel, (call) async {
        if (call.method == 'dataDirectory') return root.path;
        if (call.method == 'saveRecoveryFiles') exports++;
        return null; // Canceled picker must leave both slots/originals intact.
      });
      final drill = EndgameDrillController(); // Uses the real fixed drill root.
      addTearDown(() async {
        drill.dispose();
        ActiveSessionStore.setTestRepository(null);
        messenger.setMockMethodCallHandler(maiaEngineChannel, null);
        await root.delete(recursive: true);
      });
      if (view == 'Home Settings export') {
        await tester.runAsync(drill.restore);
      } else {
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: EndgameDrillsPage(controller: drill),
          ),
        );
        await waitFor(tester, () => drill.problem != null);
      }
      expect(drill.problem, DrillProblem.storage);
      expect(drill.unsupportedCheckpoint, false);
      expect(drill.hasAttempt, false);
      final tombstone = jsonDecode(
        File('${drills.path}/active.json').readAsStringSync(),
      ) as Map;
      expect(tombstone['data'], isNull);
      final batch = Directory('${drills.path}/recovery')
          .listSync()
          .whereType<Directory>()
          .single;
      expect(File('${batch.path}/manifest.json').existsSync(), true);
      for (final entry in originals.entries) {
        expect(
          File('${batch.path}/${entry.key}').readAsBytesSync(),
          entry.value,
        );
      }
      expect(
        File('${ordinary.directory.path}/active.json').readAsBytesSync(),
        normalBefore,
      );
      expect(exports, 0);
      if (view == 'Home Settings export') {
        expect(
          await tester.runAsync(ActiveSessionStore.hasRecoveryFiles),
          true,
        );
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: GamePage(),
          ),
        );
        await waitFor(tester, () {
          final action = find.byKey(const ValueKey('home-start-game'));
          return action.evaluate().isNotEmpty &&
              tester.widget<FilledButton>(action).onPressed != null;
        });
        await tester.tap(find.byKey(const ValueKey('home-settings-button')));
        await tester.pumpAndSettle();
        final action = find.byKey(const ValueKey('export-recovery-files'));
        await waitFor(tester, () => action.evaluate().isNotEmpty);
        expect(action, findsOneWidget);
        await tester.ensureVisible(action);
        for (var attempt = 1; attempt <= 2; attempt++) {
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(exports, attempt);
        }
      } else {
        final strings = AppLocalizations.of(
          tester.element(find.byType(EndgameDrillsPage)),
        )!;
        expect(find.text(strings.savedGameRecoveryPreserved), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final key in ['drill-storage-retry', 'start-drill']) {
          final action = find.byKey(ValueKey(key));
          await tester.ensureVisible(action);
          await tester.pumpAndSettle();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.widget<ButtonStyleButton>(action).onPressed, isNotNull);
        }
        final home = find.byKey(const ValueKey('drill-setup-home'));
        expect(home.hitTestable(), findsOneWidget);
        expect(tester.widget<IconButton>(home).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      }
      for (final entry in originals.entries) {
        expect(
          File('${batch.path}/${entry.key}').readAsBytesSync(),
          entry.value,
        );
      }
      expect(
        File('${ordinary.directory.path}/active.json').readAsBytesSync(),
        normalBefore,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
