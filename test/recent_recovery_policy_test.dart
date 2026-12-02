import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(
    () async =>
        root = await Directory.systemTemp.createTemp('maia-recent-policy-'),
  );
  tearDown(() async => root.delete(recursive: true));

  Map<String, dynamic> game({bool failed = false}) => {
    'schema': 1,
    'type': 'game',
    'pgn': '[Date "2020.01.02"]\n\n1. e4 *',
    'whiteMillis': 1234,
    'blackMillis': 5678,
    if (failed)
      'variations': [
        {
          'basePly': 1,
          'baseFen': AnalysisSession.fromPgn('1. e4 *').positions.last,
          'sanMoves': ['Qh8'],
          'annotations': [
            {
              'comments': ['JSON-only note'],
            },
          ],
        },
      ],
  };
  Map<String, dynamic> envelope(Map data) => {
    'version': 1,
    'id': 'selected-42',
    'updatedAt': '2020-01-02T03:04:05Z',
    'data': data,
  };

  for (final type in ['review', 'analysis', 'endgame-drill']) {
    test(
      'known failed $type checkpoint releases only its slot and keeps any source game',
      () async {
        final normal = SessionRepository(Directory('${root.path}/sessions'));
        await normal.save(game());
        final normalFile = File('${normal.directory.path}/active.json');
        final normalBefore = await normalFile.readAsBytes();
        final directory = type == 'endgame-drill'
            ? Directory('${root.path}/endgame-drills')
            : normal.directory;
        final source = game();
        final data = type == 'endgame-drill'
            ? {
                'schema': 1,
                'type': type,
                'version': 2,
                'game': game(failed: true),
              }
            : {
                ...game(failed: true),
                'type': type,
                if (type == 'review') 'activeGame': source,
              };
        await directory.create(recursive: true);
        await File('${directory.path}/active.json')
            .writeAsString(jsonEncode(envelope(data)));
        final store = SessionRepository(directory);
        await expectLater(
          store.load(),
          throwsA(
            isA<SavedTreeConversionException>().having(
              (e) => e.recovered,
              'known failed slot released',
              true,
            ),
          ),
        );
        expect(await SessionRepository(directory).load(), isNull);
        final recent = await store.recent();
        if (type == 'review') {
          expect(recent.single.id, 'selected-42');
          expect(recent.single.data, source);
          expect(recent.single.history.playedOn, '2020-01-02');
        } else {
          expect(
            recent,
            isEmpty,
          ); // Accepted loss of Analysis/drill checkpoint progress.
        }
        if (type == 'endgame-drill') {
          expect(await normalFile.readAsBytes(), normalBefore);
        }
        expect(await Directory('${directory.path}/recovery').exists(), false);
      },
    );
  }

  for (final suffix in ['', '.previous', '.pending']) {
    test(
      'future archive$suffix blocks read-only PGN fallback without changing either slot',
      () async {
        final store = SessionRepository(root);
        await store.save(game());
        final archive = File('${root.path}/games/selected-42.json');
        await archive.parent.create();
        await archive.writeAsString(jsonEncode(envelope(game(failed: true))));
        await File('${archive.path}$suffix').writeAsString(
          jsonEncode(envelope({...game(failed: true), 'schema': 99})),
        );
        final before = {
          for (final f in root.listSync(recursive: true).whereType<File>())
            f.path: await f.readAsBytes(),
        };
        await expectLater(
          store.readPgnForExport('selected-42'),
          throwsA(isA<UnsupportedSessionFormatException>()),
        );
        for (final entry in before.entries) {
          expect(await File(entry.key).readAsBytes(), entry.value);
        }
      },
    );
  }

  for (final future in [false, true]) {
    test(
      'a ${future ? 'future' : 'castling-rejected'} preference beside Home remains untouched',
      () async {
        final store = SessionRepository(root);
        await store.save(game());
        await store.startNew();
        final original = jsonEncode(
          future
              ? {...game(), 'schema': 99}
              : {
                  ...game(),
                  'pgn': '[SetUp "1"]\n[FEN "4k3/8/8/8/8/8/8/RK5R w KQ - 0 1"]\n\n*',
                },
        );
        SharedPreferences.setMockInitialValues({'activeSessionV1': original});
        final preferences = await SharedPreferences.getInstance();
        final before = {
          for (final f in root.listSync(recursive: true).whereType<File>())
            f.path: await f.readAsBytes(),
        };
        await expectLater(
          ActiveSessionStore.restoreOrMigrate(store, preferences),
          throwsA(
            future
                ? isA<UnsupportedSessionFormatException>()
                : isA<UnsupportedCastlingSetupException>(),
          ),
        );
        expect(preferences.getString('activeSessionV1'), original);
        for (final entry in before.entries) {
          expect(await File(entry.key).readAsBytes(), entry.value);
        }
      },
    );
  }

  test('unsupported castling in any generation never uses known-tail recovery or export', () async {
    final store = SessionRepository(root);
    final data = {
      ...game(failed: true),
      'pgn': '[SetUp "1"]\n[FEN "4k3/8/8/8/8/8/8/RK5R w KQ - 0 1"]\n\n*',
    };
    final active = File('${root.path}/active.json');
    await active.writeAsString(jsonEncode(envelope(data)));
    final before = await active.readAsBytes();
    await expectLater(
      store.load(),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    await expectLater(
      store.readPgnForExport('selected-42'),
      throwsA(isA<UnsupportedCastlingSetupException>()),
    );
    expect(await active.readAsBytes(), before);
    expect(await Directory('${root.path}/games').exists(), false);
  });
}
