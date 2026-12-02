import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'stockfish_failure_test.dart' show FakeStockfish;

const unsupported = [
  '4k3/8/8/8/8/8/8/1K5R w K - 0 1',
  '4k3/8/8/8/8/8/8/4K1R1 w K - 0 1',
  '4k3/8/8/8/8/8/8/R2K4 w Q - 0 1',
  '4k3/8/8/8/8/8/8/1R2K3 w Q - 0 1',
  '1k5r/8/8/8/8/8/8/4K3 b k - 0 1',
  '4k1r1/8/8/8/8/8/8/4K3 b k - 0 1',
  'r2k4/8/8/8/8/8/8/4K3 b q - 0 1',
  '1r2k3/8/8/8/8/8/8/4K3 b q - 0 1',
];
String pgn(String fen) => '[SetUp "1"]\n[FEN "$fen"]\n[Result "*"]\n\n*';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final fen in unsupported) {
    test('retained nonstandard castling is rejected: $fen', () {
      expect(() => AnalysisSession.validateFen(fen), throwsFormatException);
      expect(() => AnalysisSession.fromPgn(pgn(fen)), throwsFormatException);
      expect(() => BoardEditorDraft(fen), throwsFormatException);
      expect(() => MaiaEncoding.tokenizeFen(fen), throwsFormatException);
      final native = dc.Chess.fromSetup(dc.Setup.parseFen(fen));
      expect(() => standardLegalMoves(native), throwsFormatException);
      expect(
        () => ChessnutProtocol.inferLegalMove(
          native,
          ChessnutProtocol.pieceMapFromFen(fen),
        ),
        throwsFormatException,
      );
    });
  }
  test('standard rights, no-rights custom positions and stale-right cleanup remain valid', () {
    final standard = AnalysisSession.validateFen(
      'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1',
    );
    expect(
      standardLegalMoves(standard).map((m) => standardUci(standard, m)),
      containsAll(['e1g1', 'e1c1']),
    );
    for (final fen in unsupported) {
      final fields = fen.split(' ')..[2] = '-';
      expect(
        AnalysisSession.validateFen(fields.join(' ')).fen.split(' ')[2],
        '-',
      );
    }
    final stale = AnalysisSession.validateFen(
      '4k3/8/8/8/8/8/8/R3K3 w KQkq - 0 1',
    );
    expect(stale.fen.split(' ')[2], 'Q');
  });
  test('brace-comment header-looking text is not a setup or rejection', () async {
    final source =
        '[Result "*"]\n\n1. e4 {Human note\n\n [FEN "${unsupported.first}"]\nStill just text} *';
    final prefs = await SharedPreferences.getInstance();
    final original = jsonEncode({'schema': 1, 'type': 'game', 'pgn': source});
    await prefs.setString('activeSessionV1', original);
    expect((await ActiveSessionStore.load())!['pgn'], source);
    expect(prefs.getString('activeSessionV1'), original);
    final directory = await Directory.systemTemp.createTemp(
      'castling-comment-',
    );
    try {
      final store = SessionRepository(directory);
      await store.save({'schema': 1, 'type': 'game', 'pgn': source});
      expect((await store.load())!['pgn'], source);
    } finally {
      await directory.delete(recursive: true);
    }
  });
  test('failed full-FEN editor load leaves the original draft intact', () {
    final draft = BoardEditorDraft(dc.kInitialFEN);
    for (final fen in unsupported) {
      expect(() => draft.load(fen), throwsFormatException);
      expect(draft.fen, dc.kInitialFEN);
    }
  });
  test(
    'PGN import and Stockfish reject before native engine startup',
    () async {
      final engine = FakeStockfish();
      final analyzer = StockfishAnalyzer.withFactory(engine.create);
      try {
        for (final fen in unsupported) {
          await expectLater(
            PgnCollection.parse(pgn(fen)),
            throwsFormatException,
          );
          await expectLater(analyzer.evaluate(fen), throwsFormatException);
        }
        expect(engine.starts, 0);
      } finally {
        await analyzer.close();
        await engine.output.close();
      }
    },
  );
  test('legacy mutation paths preserve unsupported original and future guard precedence', () async {
    final prefs = await SharedPreferences.getInstance();
    final original = jsonEncode({
      'schema': 1,
      'type': 'game',
      'pgn': pgn(unsupported.last),
    });
    await prefs.setString('activeSessionV1', original);
    for (final operation in <Future<dynamic> Function()>[
      ActiveSessionStore.load,
      ActiveSessionStore.startNew,
      ActiveSessionStore.discardActive,
      ActiveSessionStore.clear,
      () => ActiveSessionStore.save({'type': 'game', 'pgn': '1. e4 *'}),
    ]) {
      await expectLater(operation(), throwsFormatException);
      expect(prefs.getString('activeSessionV1'), original);
    }
    final future = jsonEncode({
      'schema': 99,
      'type': 'game',
      'pgn': pgn(unsupported.last),
    });
    await prefs.setString('activeSessionV1', future);
    await expectLater(
      ActiveSessionStore.load(),
      throwsA(isA<UnsupportedSessionFormatException>()),
    );
    expect(prefs.getString('activeSessionV1'), future);
  });
  test('legacy preference rejection does not migrate, rewrite or remove original bytes', () async {
    final directory = await Directory.systemTemp.createTemp('castling-legacy-');
    try {
      final prefs = await SharedPreferences.getInstance();
      final original = jsonEncode({
        'schema': 1,
        'type': 'game',
        'pgn': pgn(unsupported.first),
        'whiteMillis': 1234,
        'blackMillis': 5678,
      });
      await prefs.setString('activeSessionV1', original);
      final store = SessionRepository(directory);
      await expectLater(
        ActiveSessionStore.restoreOrMigrate(store, prefs),
        throwsFormatException,
      );
      expect(prefs.getString('activeSessionV1'), original);
      expect(await directory.list().toList(), isEmpty);
    } finally {
      await directory.delete(recursive: true);
    }
  });
  test('known saved envelope is rejected without rollback or write', () async {
    final directory = await Directory.systemTemp.createTemp('castling-saved-');
    try {
      final file = File('${directory.path}/active.json');
      final original = jsonEncode({
        'version': 1,
        'id': 'castling-original',
        'updatedAt': '2026-01-02T03:04:05Z',
        'data': {
          'schema': 1,
          'type': 'game',
          'pgn': pgn(unsupported[1]),
          'whiteMillis': 1234,
        },
      });
      await file.writeAsString(original);
      await expectLater(
        SessionRepository(directory).load(),
        throwsFormatException,
      );
      final store = SessionRepository(directory);
      await expectLater(store.startNew(), throwsFormatException);
      await expectLater(
        store.save({'schema': 1, 'type': 'game', 'pgn': '1. e4 *'}),
        throwsFormatException,
      );
      await expectLater(
        store.readPgnForExport('castling-original'),
        throwsFormatException,
      );
      expect(await file.readAsString(), original);
      expect(await directory.list().map((f) => f.path).toList(), [file.path]);
    } finally {
      await directory.delete(recursive: true);
    }
  });
  for (final history in [false, true]) {
    testWidgets(
      'direct invalid Play ${history ? 'history' : 'setup'} never calls Maia or overwrites a source save',
      (tester) async {
        final original = {'schema': 1, 'type': 'game', 'pgn': '1. d4 *'};
        await ActiveSessionStore.save(original);
        var calls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: GamePage(
              startingFen: history ? dc.kInitialFEN : unsupported.first,
              startingPositionHistory: history
                  ? [unsupported.first, dc.kInitialFEN]
                  : null,
              startingSide: PlayerSide.black,
              maiaEvaluator: (_, _) async {
                calls++;
                return Float32List(1858);
              },
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(calls, 0);
        expect((await ActiveSessionStore.load())!['pgn'], original['pgn']);
        expect(
          find.text('Invalid position. Check the board and FEN.'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );
  }
}
