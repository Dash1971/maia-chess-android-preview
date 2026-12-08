import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Saved games written by 2.7 and older: one JSON file per game.
Future<void> writeOldGame(
  Directory directory,
  String path,
  String id,
  String pgn,
) async {
  final file = File('${directory.path}/$path');
  await file.parent.create(recursive: true);
  await file.writeAsString(
    jsonEncode({
      'version': 1,
      'id': id,
      'updatedAt': '2026-11-01T00:00:00.000Z',
      'data': {
        'schema': 1,
        'type': 'game',
        'recentState': 'completed',
        'pgn': pgn,
      },
    }),
  );
}

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('maia-update-');
  });
  tearDown(() => directory.delete(recursive: true));

  test(
    'old saved-game files move into the database, then are deleted',
    () async {
      await writeOldGame(directory, 'games/1-1.json', '1-1', '1. e4 *');
      // Only the backup copy survived an interrupted save.
      await writeOldGame(
        directory,
        'games/2-2.json.previous',
        '2-2',
        '1. d4 *',
      );
      await writeOldGame(
        directory,
        'games/import-3-3/import-3-3-00000001.json',
        'import-3-3-00000001',
        '1. c4 *',
      );
      await Directory('${directory.path}/.import-4-4.pending').create();

      final store = SessionRepository(directory);
      final games = await store.recent();

      expect(games.map((game) => game.data['pgn']).toSet(), {
        '1. e4 *',
        '1. d4 *',
        '1. c4 *',
      });
      expect(await Directory('${directory.path}/games').exists(), isFalse);
      expect(
        await Directory('${directory.path}/.import-4-4.pending').exists(),
        isFalse,
      );
      expect(store.takeUpdateFailedNotice(), isFalse);
      expect(await store.readPgnForExport('2-2'), '1. d4 *');
      expect((await store.open('1-1'))!['pgn'], '1. e4 *');
    },
  );

  test('a file that cannot be read is kept and retried; a moved game stays deleted', () async {
    await writeOldGame(directory, 'games/1-1.json', '1-1', '1. e4 *');
    final broken = File('${directory.path}/games/2-2.json');
    await broken.writeAsString('{broken');

    final store = SessionRepository(directory);
    expect((await store.recent()).single.data['pgn'], '1. e4 *');
    expect(store.takeUpdateFailedNotice(), isTrue);
    // The moved game's old file is gone; only the unreadable one stays.
    expect(await File('${directory.path}/games/1-1.json').exists(), isFalse);
    expect(await broken.exists(), isTrue);

    // The user deletes the moved game before the next launch.
    await store.delete('1-1');

    // The next launch tries again and doesn't bring the deleted game back.
    await writeOldGame(directory, 'games/2-2.json', '2-2', '1. d4 *');
    final relaunched = SessionRepository.forTesting(directory);
    final games = await relaunched.recent();
    expect(games.map((game) => game.id), ['2-2']);
    expect(relaunched.takeUpdateFailedNotice(), isFalse);
    expect(await Directory('${directory.path}/games').exists(), isFalse);
  });

  test(
    'a saved game that cannot be read is skipped and left in place',
    () async {
      final store = SessionRepository(directory);
      await store.save({'type': 'game', 'pgn': '1. e4 *'});
      await store.startNew();
      await store.save({'type': 'game', 'pgn': '1. d4 *'});
      await store.startNew();
      final ids = (await store.recent()).map((game) => game.id).toList();
      final database = await databaseFactory.openDatabase(
        '${directory.path}/games.db',
      );
      await database.update(
        'game',
        {'data': '{broken'},
        where: 'id = ?',
        whereArgs: [ids.first],
      );

      final games = await store.recent();
      expect(games.single.id, ids.last);
      expect(store.takeUnreadableNotice(), isTrue);
      final rows = await database.query(
        'game',
        where: 'id = ?',
        whereArgs: [ids.first],
      );
      expect(rows.single['data'], '{broken');
    },
  );

  test('a giant old game stays in its file and the rest move', () async {
    final note = List.filled(100000, 'Long note ').join();
    await writeOldGame(directory, 'games/1-1.json', '1-1', '1. e4 {$note} *');
    await writeOldGame(directory, 'games/2-2.json', '2-2', '1. d4 *');
    final store = SessionRepository(directory);
    expect((await store.recent()).single.id, '2-2');
    expect(store.takeUpdateFailedNotice(), isFalse);
    expect(await File('${directory.path}/games/1-1.json').exists(), isTrue);
    expect(await File('${directory.path}/games/2-2.json').exists(), isFalse);
  });

  test('an imported game over 450 KB is skipped', () async {
    // Android reads at most about 2 MB per saved row.
    final note = List.filled(50000, 'Long note ').join();
    final store = SessionRepository(directory);
    final imported = await store.importCollection(
      await PgnCollection.parse('1. e4 {$note} *\n\n1. d4 *'),
    );
    expect(imported.imported, 1);
    expect(imported.duplicates, 0);
    expect((await store.recent()).single.data['pgn'], contains('1. d4'));
  });

  test('a live-game file that cannot be read is no live game', () async {
    final store = SessionRepository(directory);
    await store.save({'type': 'game', 'pgn': '1. e4 *'});
    final active = '${directory.path}/active.json';
    await Process.run('chmod', ['a-r', active]);
    addTearDown(() => Process.run('chmod', ['u+r', active]));
    expect(await SessionRepository(directory).load(), isNull);
  });
}
