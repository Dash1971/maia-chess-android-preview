import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/src/lichess/model/common/pgn.dart';

List<PgnReadGame> readPgnGames(
  String source, {
  bool parseMoves = true,
  bool strict = true,
  void Function(int offset)? onProgress,
}) {
  final games = <PgnReadGame>[];
  visitPgnGames(
    source,
    onGame: games.add,
    parseMoves: parseMoves,
    strict: strict,
    onProgress: onProgress,
  );
  return games;
}

void main() {
  test('one native parser frames comment headers and headerless games', () {
    const fake =
        '[Event "Real"]\n\n{ Comment\n\n[Event "Fake"]\n* 0-1 }\n1. e4 *';
    for (final moves in [true, false]) {
      final games = readPgnGames(
        '$fake\n1. d4 d5 *',
        parseMoves: moves,
        strict: moves,
      );
      expect(games, hasLength(2));
      expect(games[0].game.headers['Event'], 'Real');
      expect(games[0].raw, fake);
      expect(games[1].raw, '1. d4 d5 *');
      expect(games[0].game.moves.children.length, moves ? 1 : 0);
      if (moves) {
        expect(games[0].game.comments.single, contains('[Event "Fake"]'));
      }
    }
  });
  test(
    'native comments, NAGs, variations, escaped headers and result survive',
    () {
      final game = readPgnGame(
        '[Event "a \\"quoted\\" event"]\n\n{Intro} 1. e4 \$1 {[%clk 0:00:59.123]} (1. d4 \$14 {Idea} d5) e5 1/2-1/2',
      ).game;
      expect(game.headers['Event'], 'a "quoted" event');
      expect(game.headers['Result'], '1/2-1/2');
      expect(game.comments, ['Intro']);
      expect(game.moves.children.first.data.nags, [1]);
      expect(game.moves.children[1].data.nags, [14]);
      expect(game.moves.children.first.data.comments, ['[%clk 0:00:59.123]']);
      expect(readPgnGame(game.makePgn()).game.makePgn(), game.makePgn());
    },
  );
  test('strict diagnostics reject skipped junk, unbalanced comments and variations', () {
    for (final source in [
      '1. e4 GARBAGE e5 *',
      '1. e4 {unclosed',
      '1. e4 } *',
      '1. e4 (1. d4 *',
      '1. e4 ) *',
    ]) {
      expect(() => readPgnGames(source), throwsFormatException, reason: source);
    }
    expect(() => readPgnGame('1. e4 *\n1. d4 *'), throwsFormatException);
    expect(() => readPgnGame(''), throwsFormatException);
    expect(readPgnGame('*').game.moves.children, isEmpty);
  });
  test(
    'lazy framing preserves bad unselected game without allocating its tree',
    () {
      final games = readPgnGames(
        '[Event "Good"]\n\n1. e4 *\n\n[Event "Bad"]\n\n1. e5 GARBAGE *',
        parseMoves: false,
        strict: false,
      );
      expect(games, hasLength(2));
      expect(games[1].game.headers['Event'], 'Bad');
      expect(games.every((g) => g.game.moves.children.isEmpty), isTrue);
      expect(games[1].raw, contains('GARBAGE'));
    },
  );
  test(
    'shared identity metadata retains raw duplicate headers and ignored lines',
    () {
      expect(
        readPgnGame('[Event "A"]\n[Event "B"]\n1. e4 *').lossless,
        isFalse,
      );
      expect(
        readPgnGame('[Event "A"]\n1. e4 ; human line\ne5 *').lossless,
        isFalse,
      );
      expect(readPgnGame('% escape\n1. e4 *').lossless, isFalse);
      expect(
        readPgnGame('1. e4 {human brace [%clk 0:00:59.123]} *').lossless,
        isTrue,
      );
      expect(readPgnGame('[Result "1-0"]\n1. e4 0-1').lossless, isFalse);
      expect(
        readPgnGame('[Result "1-0"]\n1. e4 *').game.headers['Result'],
        '1-0',
      );
    },
  );
  test(
    'bounded native parser rejects excessive depth, moves and UTF-8 bytes',
    () {
      expect(
        () => readPgnGame('1. e4 ${'(' * 65}1. d4${')' * 65} *'),
        throwsFormatException,
      );
      expect(
        () => readPgnGame('${List.filled(20001, 'e4').join(' ')} *'),
        throwsFormatException,
      );
      expect(
        () => readPgnGame('{${'😀' * (maxPgnBytes ~/ 4)}} *'),
        throwsFormatException,
      );
      final lazy = readPgnGames(
        '${List.filled(20001, 'e4').join(' ')} *',
        parseMoves: false,
        strict: false,
      ).single;
      expect(lazy.game.moves.children, isEmpty);
    },
  );
  test('CRLF, CR, escape lines and trailing comments retain framed source', () {
    for (final newline in ['\n', '\r\n', '\r']) {
      final source = '% escaped\n[Event "One"]\n\n1. e4 ; note\ne5 * {After}\n[Event "Two"]\n\n1. d4 *'
          .replaceAll('\n', newline);
      final games = readPgnGames(source);
      expect(games, hasLength(2));
      expect(games[0].game.moves.mainline().map((m) => m.san), ['e4', 'e5']);
      expect(games[0].raw, contains('{After}'));
      expect(games[1].game.headers['Event'], 'Two');
    }
  });
}
