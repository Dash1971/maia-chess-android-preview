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

  test('invalid active tails retain the selected logical game in Recent and release only the slot', () async {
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
      final data = {
        ...oldGame(cases[1]),
        'recentState': 'active',
        'variations': [invalid],
      };
      final original = envelope(data);
      final file = await write(original);
      await File('${file.path}.previous')
          .writeAsString('malformed previous original');
      await File('${file.path}.pending').writeAsBytes([0xe2, 0x82]);
      final before = await file.readAsBytes();
      final store = SessionRepository(directory);
      expect(
        (await store.recent(restoreBlocked: true)).single.id,
        'original-42',
      );
      expect(
        await file.readAsBytes(),
        before,
      ); // Listing never releases a slot.
      await expectLater(
        store.load(),
        throwsA(
          isA<SavedTreeConversionException>().having(
            (e) => e.recovered,
            'slot released',
            true,
          ),
        ),
      );
      expect(await SessionRepository(directory).load(), isNull);
      final archive = File('${directory.path}/games/original-42.json');
      final archived = jsonDecode(await archive.readAsString()) as Map;
      for (final key in ['id', 'updatedAt', 'gameHistory']) {
        expect(archived[key], original[key]);
      }
      expect(archived['data'], {
        ...data,
        'recentState': 'incomplete',
        'clockPaused': true,
      });
      expect(await Directory('${directory.path}/recovery').exists(), false);
      final archiveBefore = await archive.readAsBytes();
      await expectLater(
        store.open('original-42'),
        throwsA(isA<SavedTreeConversionException>()),
      );
      expect(await archive.readAsBytes(), archiveBefore);
      expect(await store.readPgnForExport('original-42'), data['pgn']);
      expect(await archive.readAsBytes(), archiveBefore);
      await store.save({'type': 'game', 'pgn': '1. d4 *'});
      expect((await store.load())!['pgn'], '1. d4 *');
      expect(
        (await store.recent()).where((game) => game.id == 'original-42'),
        hasLength(1),
      );
      expect(await archive.readAsBytes(), archiveBefore);
    }
  });

  test(
    'failed logical archival leaves the active original available for retry',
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
      final before = await file.readAsBytes();
      final obstruction = Directory(
        '${directory.path}/games/original-42.json.pending',
      );
      await obstruction.create(recursive: true);
      final store = SessionRepository(directory);
      await expectLater(store.load(), throwsA(isA<FileSystemException>()));
      expect(await file.readAsBytes(), before);
      await obstruction.delete();
      await expectLater(
        store.load(),
        throwsA(
          isA<SavedTreeConversionException>().having(
            (e) => e.recovered,
            'slot released',
            true,
          ),
        ),
      );
      expect(await store.load(), isNull);
    },
  );

  test('failed old preference keeps its logical game in Recent before removing the preference', () async {
    final data = {
      ...oldGame(cases[1]),
      'variations': [
        {
          ...cases[1]['legacyVariation'] as Map,
          'sanMoves': ['Qh8'],
        },
      ],
    };
    SharedPreferences.setMockInitialValues({
      'activeSessionV1': '  ${jsonEncode(data)}\n',
    });
    final preferences = await SharedPreferences.getInstance();
    final store = SessionRepository(directory);
    await expectLater(
      ActiveSessionStore.restoreOrMigrate(store, preferences),
      throwsA(
        isA<SavedTreeConversionException>().having(
          (e) => e.recovered,
          'slot released',
          true,
        ),
      ),
    );
    expect(preferences.getString('activeSessionV1'), isNull);
    final game = (await store.recent()).single;
    expect(game.data, data);
    expect(await store.readPgnForExport(game.id), data['pgn']);
    expect(
      await ActiveSessionStore.restoreOrMigrate(store, preferences),
      isNull,
    );
  });

  test('malformed source PGN is not a recoverable JSON-tail failure', () async {
    final file = await write(
      envelope({...oldGame(cases[1]), 'pgn': '1. Qh8 *'}),
    );
    final before = await file.readAsBytes();
    await expectLater(
      SessionRepository(directory).load(),
      throwsA(isA<FormatException>()),
    );
    expect(await file.readAsBytes(), before);
    expect(await Directory('${directory.path}/games').exists(), false);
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
