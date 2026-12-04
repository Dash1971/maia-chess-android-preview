import 'package:flutter_test/flutter_test.dart';
import 'package:dartchess/dartchess.dart' as dc;
import 'package:maia_chess/src/pgn_parser.dart';

List<PgnReadGame> readPgnGames(
  String source, {
  bool parseMoves = true,
  void Function(int offset)? onProgress,
}) {
  final games = <PgnReadGame>[];
  visitPgnGames(
    source,
    onGame: games.add,
    parseMoves: parseMoves,
    importing: true,
    onProgress: onProgress,
  );
  return games;
}

void main() {
  test('result boundaries retain headerless SAN without move numbers', () {
    const source = '1. e4 1-0 d4 d5 0-1';
    expect(dc.PgnGame.parseMultiGameLazy(source), hasLength(1));
    final records = readPgnGames(source);
    expect(records.map((r) => r.raw), ['1. e4 1-0', 'd4 d5 0-1']);
    expect(records.map((r) => r.game.headers['Result']), ['1-0', '0-1']);
    expect(records[0].game.moves.mainline().map((m) => m.san), ['e4']);
    expect(records[1].game.moves.mainline().map((m) => m.san), ['d4', 'd5']);
    expect(
      readPgnGames('1. e4 * \$1 {after} d4 *').first.raw,
      '1. e4 * \$1 {after}',
    );
    final mixed = readPgnGames(
      '1. e4 1-0 {same} d4 0-1\n{Intro}\nc4 * {tail} Nf3 *',
    );
    expect(mixed.map((game) => game.raw), [
      '1. e4 1-0 {same}',
      'd4 0-1',
      '{Intro}\nc4 * {tail}',
      'Nf3 *',
    ]);
    expect(mixed[2].game.comments, ['Intro']);
  });
  test('identical raw records keep distinct ordered source offsets', () {
    const raw = '[Event "Same"]\n\n1. e4 e5 *';
    const source = '$raw\n\n$raw';
    final records = readPgnGames(source, parseMoves: false);
    expect(records, hasLength(2));
    expect(records.map((r) => r.raw), [raw, raw]);
    expect(records.map((r) => r.endOffset), [
      source.indexOf(raw, raw.length),
      source.length,
    ]);
    expect(records.every((r) => r.game.headers['Event'] == 'Same'), isTrue);
    expect(records.every((r) => r.game.moves.children.isEmpty), isTrue);
  });
  test('comment-looking header never supplies metadata for the following real game', () {
    const first = '[Event "Real"]\n\n1. e4 {note\n\n[Event "Fake"]\nrest} e5 *';
    const second = '[Event "Actual"]\n[White "Carol"]\n\n1. d4 d5 *';
    final records = readPgnGames('$first\n\n$second', parseMoves: false);
    expect(records.map((r) => r.raw), [first, second]);
    expect(records.map((r) => r.game.headers['Event']), ['Real', 'Actual']);
    final selected = readPgnGame(records[1].raw).game;
    expect(selected.headers['White'], 'Carol');
    expect(selected.moves.mainline().map((m) => m.san), ['d4', 'd5']);
    expect(
      readPgnGame(records[0].raw)
          .game
          .moves
          .children
          .first
          .data
          .comments!
          .single,
      contains('[Event "Fake"]'),
    );
  });
  test('one native parser frames comment headers and headerless games', () {
    const fake =
        '[Event "Real"]\n\n{ Comment\n\n[Event "Fake"]\n* 0-1 }\n1. e4 *';
    for (final moves in [true, false]) {
      final games = readPgnGames('$fake\n1. d4 d5 *', parseMoves: moves);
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
  test('native leniency skips junk and repairs incomplete syntax without a second grammar', () {
    expect(
      readPgnGame('1. e4 GARBAGE e5 *').game.moves.mainline().map((m) => m.san),
      ['e4', 'e5'],
    );
    expect(
      readPgnGame('1. e4 {unclosed').game.moves.children.first.data.comments,
      ['unclosed'],
    );
    for (final source in ['1. e4 } *', '1. e4 ) *']) {
      expect(readPgnGame(source).game.moves.mainline().map((m) => m.san), [
        'e4',
      ]);
    }
    expect(
      readPgnGame('1. e4 (1. d4 *').game.moves.children.map((n) => n.data.san),
      ['e4', 'd4'],
    );
    expect(() => readPgnGame('1. e4 *\n1. d4 *'), throwsFormatException);
    expect(() => readPgnGame(''), throwsFormatException);
    expect(readPgnGame('*').game.moves.children, isEmpty);
    expect(readPgnGame('RUBBISH').game.moves.children, isEmpty);
    expect(readPgnGame('RUBBISH').lossless, isFalse);
  });
  test(
    'missing historical headers remain missing through public native APIs',
    () {
      final selected = readPgnGame('1. e4 e5 *');
      expect(selected.game.headers, {'Result': '*'});
      expect(selected.raw, '1. e4 e5 *');
      final lazy = readPgnGames('1. e4 *\n1. d4 *', parseMoves: false);
      expect(lazy.every((r) => r.game.headers['Result'] == '*'), isTrue);
      expect(lazy.every((r) => r.game.moves.children.isEmpty), isTrue);
    },
  );
  test(
    'lazy framing preserves bad unselected game without allocating its tree',
    () {
      final games = readPgnGames(
        '[Event "Good"]\n\n1. e4 *\n\n[Event "Bad"]\n\n1. e5 GARBAGE *',
        parseMoves: false,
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
      for (final (source, lossless) in [
        ('[Event "A"]\n[Event "B"]\n1. e4 *', false),
        ('[Event "A"]\n1. e4 ; human line\ne5 *', false),
        ('% escape\n1. e4 *', false),
        ('1. e4 {human brace [%clk 0:00:59.123]} *', true),
        ('[Result "1-0"]\n1. e4 0-1', false),
      ]) {
        expect(readPgnGame(source).lossless, lossless, reason: source);
      }
      expect(
        readPgnGame('[Result "1-0"]\n1. e4 *').game.headers['Result'],
        '1-0',
      );
    },
  );
  test('bounded native parser rejects excessive depth, moves and UTF-8 bytes', () {
    expect(
      readPgnGame('1. e4 ${'(' * 64}1. d4${')' * 64} *').game.moves.children,
      hasLength(2),
    );
    expect(
      () => readPgnGame('1. e4 ${'(' * 65}1. d4${')' * 65} *'),
      throwsFormatException,
    );
    expect(
      () => readPgnGame(
        '${List.filled(2001, 'e4').join(' ')} *',
        importing: true,
      ),
      throwsA(isA<PgnPlyLimitException>()),
    );
    expect(
      readPgnGame('${List.filled(2000, 'e4').join(' ')} *').game.moves
          .mainline(),
      hasLength(2000),
    );
    expect(
      () => readPgnGame('${List.filled(maxPgnNodes + 1, '--').join(' ')} *'),
      throwsFormatException,
    );
    final branching = '1. e4 ${'(1. d4) ' * 19999} *';
    expect(readPgnGame(branching).game.moves.children, hasLength(20000));
    expect(
      () => readPgnGame('1. e4 ${'(1. d4) ' * 20000} *'),
      throwsFormatException,
    );
    expect(
      () => readPgnGame('{${'😀' * (maxPgnBytes ~/ 4)}} *'),
      throwsFormatException,
    );
    for (final prefix in ['', '[Event "Long"]\n']) {
      final lazy = readPgnGames(
        '$prefix${List.filled(2001, 'e4').join(' ')} *',
        parseMoves: false,
      ).single;
      expect(lazy.game.moves.children, isEmpty);
      expect(lazy.hasContent, isTrue);
      expect(
        () => readPgnGame(lazy.raw, importing: true),
        throwsA(isA<PgnPlyLimitException>()),
      );
    }
    final deep = readPgnGames(
      '[Event "Good"]\n\n1. e4 *\n\n[Event "Deep"]\n\n1. e4 ${'(' * 65}1. d4${')' * 65} *',
      parseMoves: false,
    );
    expect(deep, hasLength(2));
    expect(readPgnGame(deep.first.raw).game.moves.children, hasLength(1));
    expect(() => readPgnGame(deep.last.raw), throwsFormatException);
  });
  test(
    'record repair recovers Event games and assigns their leading comments',
    () {
      for (final newline in ['\n', '\r\n', '\r']) {
        final source =
            '[Event "Broken"]\n1. e4 (1. d4\n'
                    '[Event "Second"]\n1. c4 1-0\n'
                    '{Third intro}\n[Event "Third"]\n1. Nf3 0-1'
                .replaceAll('\n', newline);
        final games = readPgnGames(source);
        expect(games.map((g) => g.game.headers['Event']), [
          'Broken',
          'Second',
          'Third',
        ]);
        expect(games[1].game.comments, isEmpty);
        expect(games[2].game.comments, ['Third intro']);
        expect(games[2].game.headers['Result'], '0-1');
        final saved = readPgnGame(source);
        expect(saved.raw, source);
        expect(saved.game.headers['Event'], 'Broken');
        expect(saved.game.moves.mainline().map((move) => move.san), ['e4']);
      }
    },
  );
  test('annotation floods fail before native comment parsing', () {
    final smallRecord = '1. e4 ${'{}\n' * 10000} *\n';
    validatePgnWork(smallRecord * 2);
    expect(
      () => validatePgnWork('$smallRecord$smallRecord{}'),
      throwsA(isA<PgnAnnotationLimitException>()),
    );
    final costlyRecord = '1. e4 ${'{}x' * 6600} *\n';
    validatePgnWork(costlyRecord);
    expect(
      () => validatePgnWork(costlyRecord * 2),
      throwsA(isA<PgnAnnotationLimitException>()),
    );
    var parsedGames = 0;
    final collection = costlyRecord * 260;
    expect(collection.length, lessThan(maxPgnBytes));
    expect(
      () => visitPgnGames(
        collection,
        importing: true,
        onGame: (_) => parsedGames++,
      ),
      throwsA(isA<PgnAnnotationLimitException>()),
    );
    expect(parsedGames, 0);
    for (final token in ['{}', '{}!', '{}?', '{}!?', '{}x']) {
      expect(
        () => readPgnGame('1. e4 ${token * 350000} *', importing: true),
        throwsA(isA<PgnAnnotationLimitException>()),
        reason: token,
      );
    }
    final annotated = '${List.filled(2000, 'e4 ${'{note}' * 10}\n').join()}*';
    final parsed = readPgnGame(annotated, importing: true).game;
    expect(parsed.moves.mainline(), hasLength(2000));
    expect(parsed.moves.mainline().last.comments, hasLength(10));
    expect(
      () => readPgnGame(
        '${annotated.substring(0, annotated.length - 1)}{} *',
        importing: true,
      ),
      throwsA(isA<PgnAnnotationLimitException>()),
    );
    final prefix = '1. e4 ${'{}x' * 20000}{';
    final expensive = '$prefix${'x' * (maxPgnBytes - prefix.length - 3)}} *';
    expect(expensive.length, maxPgnBytes);
    expect(
      () => readPgnGame(expensive, importing: true),
      throwsA(isA<PgnAnnotationLimitException>()),
    );
    final genuine = readPgnGame(
      '1. e4 ${List.generate(1000, (i) => '{Genuine comment $i}').join(' ')} *',
    ).game.moves.children.single.data.comments!;
    expect(genuine, hasLength(1000));
    expect(genuine.first, 'Genuine comment 0');
    expect(genuine.last, 'Genuine comment 999');
    expect(readPgnGame('*').hasContent, isFalse);
    expect(readPgnGame('R' * 4096).hasContent, isFalse);
    expect(readPgnGame('------------------------------').hasContent, isFalse);
    expect(
      readPgnGame('1. e4\u0000 e5 *').game.moves
          .mainline()
          .map((move) => move.san),
      ['e4', 'e5'],
    );
    expect(
      readPgnGame('[FEN "8/8/8/8/8/8/8/8 w - - 0 1"] *').hasContent,
      isTrue,
    );
  });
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
