import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/node.dart' as nt;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late List<Map<String, dynamic>> cases;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('maia-tree-migration-');
    cases = (jsonDecode(
      await File('test/fixtures/legacy-unplayed-cases.json').readAsString(),
    ) as List).cast<Map<String, dynamic>>();
  });
  tearDown(() async => directory.delete(recursive: true));

  Map<String, dynamic> oldGame(Map row) => {
    'schema': 1,
    'type': 'game',
    'pgn': row['pgn'],
    'variations': [row['legacyVariation']],
    'whiteMillis': 59123,
    'blackMillis': 42123,
    'clockHistory': [
      {'whiteMillis': 59123, 'blackMillis': 42123},
    ],
    'elo': 1700,
    'playerIsWhite': true,
    'recentState': 'incomplete',
  };
  Map<String, dynamic> envelope(Map data) => {
    'version': 1,
    'id': 'original-42',
    'updatedAt': '2025-08-30T12:34:56.000Z',
    'gameHistory': GameHistory.started(DateTime.utc(2025, 8, 29, 4, 5))
        .toJson(),
    'data': data,
  };
  Future<File> write(Map value, {bool archive = false}) async {
    final file = File(
      '${directory.path}/${archive ? 'games/original-42.json' : 'active.json'}',
    );
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(value));
    return file;
  }

  for (final length in [0, 1, 3]) {
    for (final archive in [false, true]) {
      test(
        'one-time conversion preserves ${archive ? 'archived' : 'active'} game identity/date/clocks and $length-ply boundary',
        () async {
          final row = cases.singleWhere((c) => c['playedPlies'] == length);
          final original = envelope(oldGame(row));
          final file = await write(original, archive: archive);
          final repository = SessionRepository(directory);
          final before = await file.readAsString();
          if (archive) {
            final listed = (await repository.recent()).single;
            expect(listed.id, original['id']);
            expect(listed.data.containsKey('variations'), isTrue);
          } else {
            expect(await repository.hasCheckpoint(), isTrue);
          }
          expect(
            await file.readAsString(),
            before,
          ); // Listing/preflight never converts.
          final data = archive
              ? (await repository.open('original-42'))!
              : (await repository.load())!;
          final savedEnvelope = jsonDecode(await file.readAsString()) as Map;
          for (final key in ['id', 'updatedAt', 'gameHistory']) {
            expect(savedEnvelope[key], original[key]);
          }
          for (final key in [
            'whiteMillis',
            'blackMillis',
            'clockHistory',
            'elo',
          ]) {
            expect(data[key], (original['data'] as Map)[key]);
          }
          expect(
            AnalysisSession.fromPgn(data['pgn'] as String).uciMoves,
            AnalysisSession.fromPgn((original['data'] as Map)['pgn'] as String)
                .uciMoves,
          );
          expect(data['pgn'], contains('Keep editable tail note'));
          expect(data.containsKey('variations'), isFalse);
          final tree = NativeTree.fromJson(data['tree'] as Map);
          expect(tree.playedPath.size, length);
          expect(
            tree.root.mainline.length,
            length + (row['lostEditableTailPliesWithoutConversion'] as int),
          );
          final recovered = tree.root.mainline.elementAt(length);
          expect(recovered.comments!.single.text, 'Keep editable tail note');
          final prose = [...tree.comments];
          tree.root.updateAll((node) {
            if (node is! nt.Branch) return;
            prose.addAll([...?node.comments, ...?node.startingComments]);
          });
          expect(prose.map((c) => c.text), contains('Before tail'));
          expect(data['schema'], 2);
          expect(recovered.nags, [1]);
          expect(tree.export(), isNot(contains('Unplayed takeback line')));
          final once = await file.readAsString();
          if (archive) {
            await repository.recent();
          } else {
            await repository.load();
          }
          expect(await file.readAsString(), once);
        },
      );
    }
  }

  for (final authoritative in [false, true]) {
    test(
      'existing PGN node recovers human JSON notes, authoritative=$authoritative',
      () async {
        final original = envelope({
          'schema': 1,
          'type': 'analysis',
          'treeIsAuthoritative': authoritative,
          'session': {'pgn': '1. e4 *'},
          'variations': [
            {
              'basePly': 0,
              'baseFen': AnalysisSession.start().positions.first,
              'sanMoves': ['e4'],
              'annotations': [
                {
                  'comments': [
                    'Human JSON note [%eval 9.99] [%clk 0:00:01] [%csl Ge4] [%anno "Author"]',
                  ],
                  'startingComments': ['Before move'],
                  'nags': [1, 10],
                },
              ],
            },
          ],
        });
        final file = await write(original);
        final converted = (await SessionRepository(directory).load())!;
        final tree = NativeTree.fromJson(converted['tree'] as Map);
        final move = tree.root.children.single;
        expect(move.comments!.single.text, 'Human JSON note');
        expect(move.comments!.single.shapes, hasLength(1));
        expect(move.comments!.single.commands, ['[%anno "Author"]']);
        // Mainline starting prose is serialized before move one, becoming
        // native PGN root prose on reopen without losing its placement.
        expect(
          tree.comments.map((comment) => comment.text),
          contains('Before move'),
        );
        expect(move.nags, [10]);
        expect(move.clock, isNull);
        expect(tree.export(), isNot(contains('[%eval')));
        final once = await file.readAsString();
        final reloaded = (await SessionRepository(directory).load())!;
        expect(
          NativeTree.fromJson(reloaded['tree'] as Map).export(),
          tree.export(),
        );
        expect(await file.readAsString(), once);
        final saved = jsonDecode(once) as Map;
        for (final field in ['id', 'updatedAt', 'gameHistory']) {
          expect(saved[field], original[field]);
        }
      },
    );
  }

  test(
    'Review and source game convert independently before a single atomic write',
    () async {
      final outer = cases[1], source = cases[2];
      final session = AnalysisSession.fromPgn(outer['pgn'] as String);
      final data = {
        'schema': 1,
        'type': 'review',
        'session': session.toJson(),
        'variations': [outer['legacyVariation']],
        'activeGame': oldGame(source),
        'currentFen': session.positions.last,
        'flipped': true,
      };
      final file = await write(envelope(data));
      final converted = (await SessionRepository(directory).load())!;
      expect(NativeTree.fromJson(converted['tree'] as Map).playedPath.size, 1);
      expect(
        NativeTree.fromJson((converted['activeGame'] as Map)['tree'] as Map)
            .playedPath
            .size,
        3,
      );
      expect(converted['currentFen'], data['currentFen']);
      expect(converted['flipped'], isTrue);
      expect(
        (jsonDecode(await file.readAsString()) as Map)['id'],
        'original-42',
      );
    },
  );

  test('invalid active tails preserve every original generation and release the active slot', () async {
    for (final invalid in [
      {
        ...cases[1]['legacyVariation'] as Map,
        'baseFen': AnalysisSession.start().positions.single,
      },
      {
        ...cases[1]['legacyVariation'] as Map,
        'sanMoves': ['Qh8'],
      },
    ]) {
      final file = await write(
        envelope({
          ...oldGame(cases[1]),
          'variations': [invalid],
        }),
      );
      await File('${file.path}.previous')
          .writeAsString('malformed previous original');
      await File('${file.path}.pending').writeAsBytes([0xe2, 0x82]);
      final originals = <String, List<int>>{
        for (final suffix in ['', '.previous', '.pending'])
          'active.json$suffix': await File('${file.path}$suffix').readAsBytes(),
      };
      final store = SessionRepository(directory);
      final filesBeforeListing = await directory
          .list(recursive: true)
          .map((e) => e.path)
          .toSet();
      expect(await store.hasCheckpoint(), true);
      expect(
        (await store.recent(restoreBlocked: true)).single.id,
        'original-42',
      );
      expect(
        await directory.list(recursive: true).map((e) => e.path).toSet(),
        filesBeforeListing,
      );
      SavedTreeConversionException? failure;
      try {
        await store.load();
        fail('conversion must be reported');
      } on SavedTreeConversionException catch (error) {
        failure = error;
      }
      expect(failure.recovered, true);
      final batch = Directory(
        '${directory.path}/recovery/${failure.recoveryId}',
      );
      for (final original in originals.entries) {
        expect(
          await File('${batch.path}/${original.key}').readAsBytes(),
          original.value,
        );
      }
      final manifest = jsonDecode(
        await File('${batch.path}/manifest.json').readAsString(),
      ) as Map;
      expect(manifest['originalId'], 'original-42');
      expect((manifest['files'] as Map).keys.toSet(), originals.keys.toSet());
      final once = await batch.list().length;
      expect(await store.load(), isNull);
      expect(await SessionRepository(directory).load(), isNull);
      expect(await batch.list().length, once);
      await store.save({'type': 'game', 'pgn': '*'});
      expect((await store.load())!['pgn'], '*');
      for (final original in originals.entries) {
        expect(
          await File('${batch.path}/${original.key}').readAsBytes(),
          original.value,
        );
      }
    }
  });

  test('unfinished recovery copies are retained but not offered as a complete export', () async {
    final partial = Directory('${directory.path}/recovery/unfinished');
    await partial.create(recursive: true);
    final raw = File('${partial.path}/.copy-active.json');
    await raw.writeAsBytes([0xe2, 0x82]);
    await File('${partial.path}/active.json').writeAsString('opaque original');
    await File('${partial.path}/.manifest.pending').writeAsString('{partial');
    expect(await SessionRepository(directory).hasRecoveryFiles(), false);
    expect(await raw.readAsBytes(), [0xe2, 0x82]);
  });

  test(
    'a failed recovery copy leaves the original active record and can retry',
    () async {
      final file = await write(
        envelope({
          ...oldGame(cases[1]),
          'variations': [
            {
              ...cases[1]['legacyVariation'] as Map,
              'sanMoves': ['Qh8'],
            },
          ],
        }),
      );
      final original = await file.readAsBytes();
      final obstruction = File('${directory.path}/recovery');
      await obstruction.writeAsString('blocked directory');
      final store = SessionRepository(directory);
      await expectLater(store.load(), throwsA(isA<FileSystemException>()));
      expect(await file.readAsBytes(), original);
      expect(await File('${file.path}.previous').exists(), false);
      await obstruction.delete();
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
      expect(await store.load(), isNull);
    },
  );

  test('an unconvertible old preference is preserved exactly before its active slot is released', () async {
    final payload = jsonEncode({
      ...oldGame(cases[1]),
      'variations': [
        {
          ...cases[1]['legacyVariation'] as Map,
          'sanMoves': ['Qh8'],
        },
      ],
    });
    final original = '  $payload\n';
    SharedPreferences.setMockInitialValues({'activeSessionV1': original});
    final preferences = await SharedPreferences.getInstance();
    final store = SessionRepository(directory);
    SavedTreeConversionException? failure;
    try {
      await ActiveSessionStore.restoreOrMigrate(store, preferences);
      fail('must report');
    } on SavedTreeConversionException catch (error) {
      failure = error;
    }
    expect(failure.recovered, true);
    expect(
      await File(
        '${directory.path}/recovery/${failure.recoveryId}/activeSessionV1.json',
      ).readAsBytes(),
      utf8.encode(original),
    );
    expect(preferences.getString('activeSessionV1'), isNull);
    expect(
      await ActiveSessionStore.restoreOrMigrate(store, preferences),
      isNull,
    );
  });

  for (final suffix in ['', '.previous', '.pending']) {
    test(
      'a future tree in active$suffix prevents recovery or any rotation',
      () async {
        final file = await write(
          envelope({
            ...oldGame(cases[1]),
            'variations': [
              {
                ...cases[1]['legacyVariation'] as Map,
                'sanMoves': ['Qh8'],
              },
            ],
          }),
        );
        final future = File('${file.path}$suffix');
        await future.writeAsString(
          jsonEncode(
            envelope({
              'type': 'game',
              'pgn': '*',
              'tree': {'version': 3},
            }),
          ),
        );
        final originals = <String, List<int>>{
          for (final generation in ['', '.previous', '.pending'])
            if (await File('${file.path}$generation').exists())
              generation: await File('${file.path}$generation').readAsBytes(),
        };
        await expectLater(
          SessionRepository(directory).load(),
          throwsA(isA<UnsupportedSessionFormatException>()),
        );
        for (final original in originals.entries) {
          expect(
            await File('${file.path}${original.key}').readAsBytes(),
            original.value,
          );
        }
        expect(await Directory('${directory.path}/recovery').exists(), false);
      },
    );
  }

  test('a conversion write failure keeps the source and can retry without data loss', () async {
    final file = await write(envelope(oldGame(cases[1])));
    final original = await file.readAsString();
    final obstruction = Directory('${file.path}.pending');
    await obstruction.create();
    final store = SessionRepository(directory);
    await expectLater(store.load(), throwsA(isA<FileSystemException>()));
    expect(await file.readAsString(), original);
    await obstruction.delete();
    final converted = (await store.load())!;
    expect(converted.containsKey('variations'), isFalse);
    expect(NativeTree.fromJson(converted['tree'] as Map).playedPath.size, 1);
  });
  test('invalid archived legacy tail remains listed and byte-identical until selected load reports failure', () async {
    final bad = {
      ...oldGame(cases[1]),
      'variations': [
        {
          ...cases[1]['legacyVariation'] as Map,
          'sanMoves': ['Qh8'],
        },
      ],
    };
    final file = await write(envelope(bad), archive: true);
    final before = await file.readAsString();
    final store = SessionRepository(directory);
    expect((await store.recent()).single.id, 'original-42');
    expect(await file.readAsString(), before);
    await expectLater(
      store.open('original-42'),
      throwsA(isA<SavedTreeConversionException>()),
    );
    expect(await file.readAsString(), before);
    expect((await store.recent()).single.id, 'original-42');
  });

  for (final preferences in [false, true]) {
    test(
      'history is frozen before successful PGN reserialization (preferences=$preferences)',
      () async {
        final data = {
          ...oldGame(cases[1]),
          'pgn': '[Date "2000.01.01"]\n[Date "2001.02.03"]\n\n1. e4 *',
        };
        expect(GameHistory.fromLegacy(data).playedOn, isNull);
        final store = SessionRepository(directory);
        if (preferences) {
          SharedPreferences.setMockInitialValues({
            'activeSessionV1': jsonEncode(data),
          });
          await ActiveSessionStore.restoreOrMigrate(
            store,
            await SharedPreferences.getInstance(),
          );
        } else {
          final value = envelope(data)..remove('gameHistory');
          await write(value);
          await store.load();
        }
        final current = jsonDecode(
          await File('${directory.path}/active.json').readAsString(),
        ) as Map;
        expect(
          (current['data'] as Map)['pgn'],
          contains('[Date "2001.02.03"]'),
        );
        expect(GameHistory.fromJson(current['gameHistory']).playedOn, isNull);
        expect(
          (await store.recent(restoreBlocked: true)).single.history.playedOn,
          isNull,
        );
      },
    );
  }

  test('read-only export recovers legacy annotations without rewriting the archive', () async {
    final file = await write(envelope(oldGame(cases[1])), archive: true);
    final before = await file.readAsString();
    final pgn = await SessionRepository(directory)
        .readPgnForExport('original-42');
    expect(pgn, contains('Keep editable tail note'));
    expect(await file.readAsString(), before);
    expect(await File('${file.path}.previous').exists(), isFalse);
  });
  test('collection duplicate fingerprints do not rewrite unrelated legacy archives', () async {
    final file = await write(envelope(oldGame(cases[1])), archive: true);
    final before = await file.readAsString();
    await SessionRepository(directory)
        .importCollection(await PgnCollection.parse('1. d4 d5 *'));
    expect(await file.readAsString(), before);
    expect(await File('${file.path}.previous').exists(), isFalse);
  });
}
