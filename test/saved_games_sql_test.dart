import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures/saved_game.dart';

void main() {
  late Directory directory;
  late SessionRepository store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('maia-saved-sql-');
    store = SessionRepository(directory);
  });
  tearDown(() => directory.delete(recursive: true));

  String game(int i) => '[Event "Game $i"]\n[Result "*"]\n\n1. e4 *';
  Future<PgnCollection> games(int count) => PgnCollection.parse(
    [for (var i = 0; i < count; i++) game(i)].join('\n\n'),
  );

  test('a failed live-game write keeps the previous save whole', () async {
    await store.save({'type': 'game', 'pgn': '1. e4 *'});
    // A directory where the temporary file goes makes the next write fail,
    // as a full disk would.
    await Directory('${directory.path}/active.json.tmp').create();
    await expectLater(
      store.save({'type': 'game', 'pgn': '1. d4 *'}),
      throwsA(isA<FileSystemException>()),
    );
    final restarted = SessionRepository(directory);
    expect(savedGamePgn((await restarted.load())!), '1. e4 *');
  });

  test(
    'a version 1 database gains fingerprints and still finds duplicates',
    () async {
      final source = await Directory.systemTemp.createTemp(
        'maia-saved-sql-v2-',
      );
      addTearDown(() => source.delete(recursive: true));
      final first = SessionRepository(source);
      await first.importCollection(await games(3));
      final rows = await (await first.databaseForTesting).query(
        'game',
        columns: ['id', 'lastModified', 'data'],
      );

      // The same games in the 2.8.0-beta.2 table, without fingerprint columns.
      final v1 = await databaseFactory.openDatabase(
        '${directory.path}/games.db',
        options: OpenDatabaseOptions(
          version: 1,
          singleInstance: false,
          onCreate: (db, _) => db.execute(
            'CREATE TABLE game(id TEXT PRIMARY KEY NOT NULL, '
            'lastModified TEXT NOT NULL, data TEXT NOT NULL)',
          ),
        ),
      );
      for (final row in rows) {
        await v1.insert('game', row);
      }
      await v1.close();

      final result = await store.importCollection(await games(4));
      expect(result.imported, 1);
      expect(result.duplicates, 3);
      final db = await store.databaseForTesting;
      expect(await db.getVersion(), 2);
      expect(await db.query('game', where: 'fingerprint IS NULL'), isEmpty);
      expect(await db.query('game'), hasLength(4));
    },
  );

  test('a database an older build reopened still opens', () async {
    // An older build resets the version number but keeps the new columns.
    final reopened = await databaseFactory.openDatabase(
      '${directory.path}/games.db',
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE game(id TEXT PRIMARY KEY NOT NULL, '
          'lastModified TEXT NOT NULL, data TEXT NOT NULL, '
          'fingerprint TEXT, importFingerprint TEXT)',
        ),
      ),
    );
    await reopened.close();
    expect((await store.importCollection(await games(2))).imported, 2);
    expect(await (await store.databaseForTesting).getVersion(), 2);
  });

  test('a saved game is checked again at the next import', () async {
    await store.save({
      'type': 'game',
      'pgn': game(1),
      'recentState': 'completed',
    });
    await store.startNew();
    final db = await store.databaseForTesting;
    expect(
      (await db.query('game', columns: ['fingerprint'])).single['fingerprint'],
      isNull,
    );
    final result = await store.importCollection(await games(2));
    expect(result.duplicates, 1);
    expect(result.imported, 1);
    expect(await db.query('game', where: 'fingerprint IS NULL'), isEmpty);
  });

  test('delete and export work past one statement\'s 500 games', () async {
    final result = await store.importCollection(await games(1200));
    expect(result.imported, 1200);
    final ids = [for (final game in await store.recent()) game.id];
    expect(ids, hasLength(1200));

    final convert = await store.exportReader(ids);
    expect(ids.map(convert).whereType<String>(), hasLength(1200));

    await store.deleteMany(ids.take(1100));
    expect(await store.recent(), hasLength(100));
    await store.deleteMany(ids);
    expect(await store.recent(), isEmpty);
  });
}
