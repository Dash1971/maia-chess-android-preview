import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'endgame_drill_controller_test.dart' show FixedPositions, policy;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late SessionRepository ordinary;
  late EndgameDrillController c;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('maia-endgame-store-');
    ordinary = SessionRepository(Directory('${directory.path}/sessions'));
    ActiveSessionStore.setTestRepository(ordinary);
    c = EndgameDrillController(
      responseDelay: (_) async {},
      store: EndgameDrillStore(
        repository: SessionRepository(Directory('${directory.path}/drills')),
      ),
      positions: FixedPositions(),
      evaluator: (_, _) async => policy(),
    );
    await ordinary.save({
      'schema': 1,
      'type': 'game',
      'recentState': 'active',
      'pgn': '[Date "2026.11.20"]\n[Result "*"]\n\n1. e4 *',
      'playerIsWhite': true,
      'elo': 1600,
    });
  });
  tearDown(() async {
    c.dispose();
    ActiveSessionStore.setTestRepository(null);
    await directory.delete(recursive: true);
  });
  test('drill autosaves never change the ordinary checkpoint or recent-game archive', () async {
    final file = File('${directory.path}/sessions/active.json'),
        before = await File('${directory.path}/sessions/active.json')
            .readAsString();
    final recentBefore = await ordinary.recent();
    expect(
      await c.newPosition(
        const DrillConfig(kind: EndgameKind.queen, noPawns: true),
      ),
      true,
    );
    await c.pause();
    await c.newPosition(c.config!, retry: true);
    await c.pause();
    expect(await file.readAsString(), before);
    expect((await ordinary.recent()).length, recentBefore.length);
    expect(await Directory('${directory.path}/drills/games').exists(), false);
  });
  test(
    'explicit save is idempotent and never replaces the active ordinary game',
    () async {
      final before = await File('${directory.path}/sessions/active.json')
          .readAsString();
      await c.newPosition(
        const DrillConfig(kind: EndgameKind.queen, noPawns: true),
      );
      final id = c.attemptId!;
      expect(await c.saveGame(), true);
      expect(await c.saveGame(), true);
      final saved = (await ordinary.recent()).where((g) => g.id == id).toList();
      expect(saved.length, 1);
      expect(saved.single.isIncomplete, true);
      expect(
        AnalysisSession.fromPgn(saved.single.data['pgn'] as String)
            .positions
            .first,
        c.start!.fen,
      );
      expect(
        await File('${directory.path}/sessions/active.json').readAsString(),
        before,
      );
    },
  );
  test(
    'separate atomic checkpoint restores paused after ordinary play changes',
    () async {
      await c.newPosition(
        const DrillConfig(kind: EndgameKind.rookPawn, seconds: 120),
      );
      await c.pause();
      final root = c.start!.fen;
      await ordinary.startNew();
      await ordinary.save({'type': 'game', 'pgn': '1. d4 *'});
      final restored = EndgameDrillController(
        responseDelay: (_) async {},
        store: EndgameDrillStore(
          repository: SessionRepository(Directory('${directory.path}/drills')),
        ),
      );
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.start!.fen, root);
      expect(restored.paused, true);
      expect(restored.config!.seconds, 120);
    },
  );
  test(
    'saving again preserves a drill subsequently continued as an ordinary game',
    () async {
      await c.newPosition(
        const DrillConfig(kind: EndgameKind.queen, noPawns: true),
      );
      await c.saveGame();
      final id = c.attemptId!;
      await ordinary.open(id);
      final continued = Map<String, dynamic>.from((await ordinary.load())!)
        ..remove('drillAttemptId');
      continued['pgn'] = '[Date "2026.11.29"]\n[Result "*"]\n\n1. d4 *';
      await ordinary.save(continued);
      await ordinary.startNew();
      final before = await ordinary.readPgnForExport(id);
      await c.saveGame();
      await c.saveGame();
      expect(await ordinary.readPgnForExport(id), before);
      final saved = (await ordinary.recent())
          .where((g) => g.data['drillAttemptId'] == id)
          .toList();
      expect(saved.length, 1);
    },
  );
}
