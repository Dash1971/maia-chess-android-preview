import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/node.dart' as nt;

void main() {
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
          final data = archive
              ? (await repository.recent()).single.data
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
          expect(tree.export(), contains('Unplayed takeback line'));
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

  test('invalid or ambiguous tail keeps the original record byte-for-byte and blocks writes', () async {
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
      final original = await file.readAsString();
      final store = SessionRepository(directory);
      await expectLater(
        store.load(),
        throwsA(isA<SavedTreeConversionException>()),
      );
      expect(await file.readAsString(), original);
      await expectLater(
        store.save({'type': 'game', 'pgn': '*'}),
        throwsA(isA<SavedTreeConversionException>()),
      );
      expect(await file.readAsString(), original);
      expect(await File('${file.path}.pending').exists(), isFalse);
    }
  });

  test(
    'a newer tree in pending preflights before any migration or rotation',
    () async {
      final file = await write(envelope(oldGame(cases[1])));
      final original = await file.readAsString();
      final pending = File('${file.path}.pending');
      await pending.writeAsString(
        jsonEncode(
          envelope({
            'type': 'game',
            'pgn': '*',
            'tree': {'version': 2},
          }),
        ),
      );
      final future = await pending.readAsString();
      await expectLater(
        SessionRepository(directory).load(),
        throwsA(isA<UnsupportedSessionFormatException>()),
      );
      expect(await file.readAsString(), original);
      expect(await pending.readAsString(), future);
    },
  );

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
}
