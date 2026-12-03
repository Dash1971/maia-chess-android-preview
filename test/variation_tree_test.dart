import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/uci.dart';

import 'support/legacy_tree_fixture.dart';
import 'fixtures/full_native_tree.dart';

void main() {
  final session = AnalysisSession.fromPgn(
    '1. e4 c5 2. Nf3 d6 3. d4 cxd4 4. Nxd4 *',
  );
  LegacyVariation segment(
    int start,
    int end, {
    List<LegacyVariation> children = const [],
    String? comment,
  }) => LegacyVariation(
    basePly: start,
    baseFen: session.positions[start],
    sanMoves: session.sanMoves.sublist(start, end),
    children: children,
    annotations: comment == null
        ? const []
        : [
            {
              'comments': [comment],
              'nags': [1],
            },
          ],
  );
  test(
    'all 32 legacy segmentations become one native continuation with notes',
    () {
      final descriptors = <LegacyVariation>[];
      for (var mask = 0; mask < 32; mask++) {
        final cuts = [
          1,
          for (var i = 2; i < session.sanMoves.length; i++)
            if ((mask & (1 << (i - 2))) != 0) i,
          session.sanMoves.length,
        ];
        LegacyVariation? tail;
        for (var i = cuts.length - 2; i >= 0; i--) {
          tail = segment(
            cuts[i],
            cuts[i + 1],
            children: tail == null ? [] : [tail],
            comment: 'Note at ${cuts[i]}',
          );
        }
        descriptors.add(tail!);
      }
      final tree = readSessionTree({
        'variations': descriptors.map((v) => v.toJson()).toList(),
      }, '1. e4 *');
      expect(tree.playedPath.size, 1);
      expect(tree.root.mainline.map((n) => n.sanMove.san), session.sanMoves);
      final nodes = tree.root.mainline.toList();
      for (var i = 1; i < nodes.length; i++) {
        expect(nodes[i].comments!.map((c) => c.text), ['Note at $i']);
        expect(nodes[i].nags, [1]);
      }
      final canonical = jsonEncode(tree.toJson());
      expect(
        jsonEncode(NativeTree.fromJson(tree.toJson()).toJson()),
        canonical,
      );
    },
  );

  for (final length in [0, 1, 3]) {
    test(
      'played boundary $length retains a native editable tail without extending actual PGN',
      () {
        final sans = session.sanMoves.take(length).toList();
        final main = NativeTree.fromPgn('*')..recordLine(sans, []);
        final tree = readSessionTree({
          'variations': [
            segment(
              length,
              session.sanMoves.length,
              comment: 'Keep tail',
            ).toJson(),
          ],
        }, main.export());
        expect(tree.playedPath.size, length);
        expect(tree.root.mainline.length, session.sanMoves.length);
        final reopened = NativeTree.fromJson(tree.toJson());
        expect(reopened.playedPath, tree.playedPath);
        expect(AnalysisSession.fromPgn(reopened.exportPlayed()).sanMoves, sans);
        final tail = reopened.root
            .branchesOn(reopened.root.mainlinePath)
            .elementAt(length);
        expect(tail.comments!.single.text, 'Keep tail');
        expect(tail.nags, [1]);
      },
    );
  }

  test('PGN computed metadata supersedes JSON while human prose survives', () {
    final tree = readSessionTree({
      'variations': [
        segment(0, 1, comment: 'Additional human note').toJson(),
        segment(
          0,
          1,
          comment: 'Recorded note [%eval 9.99] [%clk 0:00:01]',
        ).toJson(),
      ],
    }, '1. e4 \$2 {Recorded note [%eval 0.31] [%clk 0:00:59.123]} *');
    expect(tree.export(), contains('Recorded note'));
    expect(tree.export(), contains('Additional human note'));
    expect(RegExp('Recorded note').allMatches(tree.export()), hasLength(1));
    expect(tree.export(), contains('[%eval 0.31]'));
    expect(tree.export(), isNot(contains('[%eval 9.99]')));
    expect(tree.root.children.single.nags, [2]);
    expect(
      tree.root.children.single.clock,
      const Duration(milliseconds: 59123),
    );
  });

  for (final operation in ['promote', 'delete sibling']) {
    test('played context survives duplicate $operation and serialization', () {
      final tree = NativeTree.fromPgn(
        '1. e4 {first} (1. e4 {second} e5 {second continuation [%clk 0:00:59.123]}) '
        '(1. e4 {third}) e5 *',
      );
      final first = tree.root.children.first;
      final second = tree.root.children[1];
      tree.playedPath = UciPath.fromId(second.id) + second.children.single.id;
      if (operation == 'promote') {
        tree.root.promoteAt(tree.playedPath, toMainline: true);
      } else {
        tree.root.deleteAt(UciPath.fromId(first.id));
      }
      final expected = tree.root.nodeAt(tree.playedPath).position.fen;
      for (final clone in [tree.copy(), NativeTree.fromJson(tree.toJson())]) {
        final selected = clone.root.branchAt(clone.playedPath)!;
        expect(selected.comments!.single.text, 'second continuation');
        expect(selected.clock, const Duration(milliseconds: 59123));
        expect(selected.position.fen, expected);
        expect(clone.root.children.first.comments!.single.text, 'second');
        expect(clone.export(), contains('third'));
        final played = NativeTree.fromPgn(clone.exportPlayed());
        expect(
          played.root.mainline.last.comments!.single.text,
          'second continuation',
        );
        expect(
          played.root.mainline.last.clock,
          const Duration(milliseconds: 59123),
        );
      }
    });
  }

  test('deleted source suffix is restored exactly without unrelated alternatives or growth', () {
    var source = NativeTree.fromPgn(
      '1. e4 {Source [%clk 0:00:59.123]} '
      '(1. e4 {Other [%clk 0:00:17.5]} e5) '
      'e5 {Source reply} (1... c5 {Deleted unrelated alternative}) *',
    );
    final edited = source.copy();
    edited.root.deleteAt(source.playedPath.truncate(1));
    edited.playedPath = UciPath.empty;
    String? once;
    for (var reopen = 0; reopen < 4; reopen++) {
      source = edited.copy()..restorePlayedLine(source, UciPath.empty);
      expect(source.root.children, hasLength(2));
      expect(source.root.mainline.first.comments!.single.text, 'Source');
      expect(
        source.root.mainline.first.clock,
        const Duration(milliseconds: 59123),
      );
      expect(source.export(), contains('Other'));
      expect(source.export(), isNot(contains('Deleted unrelated alternative')));
      final reopened = NativeTree.fromJson(source.toJson());
      expect(
        reopened.root.branchAt(reopened.playedPath)!.comments!.single.text,
        'Source reply',
      );
      once ??= reopened.export();
      expect(reopened.export(), once);
      source = reopened;
    }
  });

  test(
    'restoring after middle-duplicate deletion keeps every live ID unique',
    () {
      final source = NativeTree.fromPgn(
        '1. e4 {Source [%clk 0:00:59.123]} e5 *',
      );
      final edited = NativeTree.fromPgn(
        '1. e4 {Other} (1. e4 {Middle}) (1. e4 {Last}) *',
      );
      edited.root.deleteAt(UciPath.fromId(edited.root.children[1].id));
      edited.restorePlayedLine(source, UciPath.empty);
      expect(edited.root.children.map((node) => node.id).toSet(), hasLength(3));
      expect(edited.root.children.first.comments!.single.text, 'Source');
      for (final child in edited.root.children) {
        expect(edited.root.branchAt(UciPath.fromId(child.id)), same(child));
      }
      for (final clone in [
        edited.copy(),
        NativeTree.fromJson(edited.toJson()),
      ]) {
        expect(clone.root.children.map((node) => node.comments!.single.text), [
          'Source',
          'Other',
          'Last',
        ]);
        expect(
          clone.root.mainline.first.clock,
          const Duration(milliseconds: 59123),
        );
      }
    },
  );

  test('native insertion merges shared prefixes and preserves different descendants', () {
    final tree = readSessionTree({
      'variations': [
        segment(
          1,
          3,
          comment: 'First note',
          children: [segment(3, 7)],
        ).toJson(),
        segment(
          1,
          7,
          comment: 'Second note',
          children: [
            LegacyVariation(
              basePly: 3,
              baseFen: session.positions[3],
              sanMoves: ['Nc6'],
            ).toJson(),
          ].map((v) => LegacyVariation.fromJson(v)).toList(),
        ).toJson(),
      ],
    }, '1. e4 e5 *');
    final c5 = tree.root.children.single.children[1];
    expect(c5.comments!.map((c) => c.text), ['First note', 'Second note']);
    expect(c5.children.single.children.map((n) => n.sanMove.san), [
      'd6',
      'Nc6',
    ]);
  });

  test(
    'ambiguous parent, illegal saved SAN, and unsupported native format fail',
    () {
      final descriptor = segment(1, 3).toJson();
      expect(
        () => readSessionTree({
          'variations': [
            {...descriptor, 'baseFen': session.positions[0]},
          ],
        }, '1. e4 *'),
        throwsFormatException,
      );
      expect(
        () => readSessionTree({
          'variations': [
            {
              ...descriptor,
              'sanMoves': ['Qh8'],
            },
          ],
        }, '1. e4 *'),
        throwsFormatException,
      );
      expect(
        () => NativeTree.fromJson({'version': 3}),
        throwsA(isA<UnsupportedSessionFormatException>()),
      );
      final tree = NativeTree.fromPgn('1. e4 *');
      expect(
        () => NativeTree.fromJson({...tree.toJson(), 'playedPath': 'x'}),
        throwsFormatException,
      );
      expect(tree.root.nodeAtOrNull(UciPath.empty), same(tree.root));
    },
  );
  test('unplayed top-level parents resolve uniquely and reject transposed ambiguity', () {
    final first = LegacyVariation(
      basePly: 0,
      baseFen: session.positions.first,
      sanMoves: const ['Nf3', 'Nf6', 'Nc3', 'Nc6'],
    );
    final other = LegacyVariation(
      basePly: 0,
      baseFen: session.positions.first,
      sanMoves: const ['Nc3', 'Nc6', 'Nf3', 'Nf6'],
    );
    final fen = AnalysisSession.fromPgn('1. Nf3 Nf6 2. Nc3 Nc6 *')
        .positions
        .last;
    final orphan = LegacyVariation(
      basePly: 4,
      baseFen: fen,
      sanMoves: const ['e4'],
    );
    final recovered = readSessionTree({
      'variations': [first.toJson(), orphan.toJson()],
    }, '*');
    expect(recovered.root.mainline.last.sanMove.san, 'e4');
    expect(recovered.playedPath.size, 0);
    expect(
      () => readSessionTree({
        'variations': [first.toJson(), other.toJson(), orphan.toJson()],
      }, '*'),
      throwsFormatException,
    );
  });
  test('application import does not enable another chess rules variant', () {
    expect(
      () => AnalysisSession.fromPgn('[Variant "Crazyhouse"]\n\n1. e4 *'),
      throwsFormatException,
    );
  });
  test('human root prose sharing a generated-note prefix survives export copy and reopen', () {
    const prose = 'Unplayed takeback lines explain the alternative';
    const oldNote = 'Unplayed takeback line after ply 1: 1... c5 *';
    final tree = NativeTree.fromPgn('{ $prose } {$oldNote} 1. e4 *');
    final copied = tree.copy();
    final exported = copied.exportPlayed();
    expect(exported, contains(prose));
    expect(NativeTree.fromPgn(exported).comments.map((c) => c.text), [
      prose,
      oldNote,
    ]);
    tree.root.addMoveAt(
      tree.playedPath,
      tree.root.nodeAt(tree.playedPath).position.parseSan('c5')!,
    );
    final withTail = tree.exportPlayed();
    expect(withTail, contains(prose));
    expect(RegExp('Analysis after ply 1:').allMatches(withTail), hasLength(1));
    expect(RegExp(RegExp.escape(oldNote)).allMatches(withTail), hasLength(1));
    expect(NativeTree.fromJson(tree.toJson()).exportPlayed(), withTail);
    expect(NativeTree.fromPgn(withTail).exportPlayed(), withTail);
  });
  test('terminal portable description retains header-looking prose and blank lines', () {
    const note = 'Intro\n[White "inside comment"]\n\nLast paragraph';
    for (final (ply, moves) in [
      (0, <String>[]),
      (1, ['e4']),
    ]) {
      final tree = NativeTree.fromPgn('1. e4 e5 {$note} *');
      tree.playedPath = tree.playedPath.truncate(ply);
      final full = tree.export();
      final portable = tree.exportPlayed();
      expect(full, contains(note));
      expect(portable, contains(note));
      expect(portable, contains('Analysis after ply $ply:'));
      expect(AnalysisSession.fromPgn(portable).sanMoves, moves);
      expect(NativeTree.fromJson(tree.toJson()).export(), full);
    }
  });

  test('conversion removes the exact historical header-stripped description only', () {
    const note = 'Intro\n[White "inside comment"]\n\nLast paragraph';
    const historical =
        'Unplayed takeback line after ply 1: 1... e5 ( Intro\nLast paragraph ) *';
    const prose = 'Unplayed takeback lines explain the alternative';
    final tree = readSessionTree({
      'variations': [
        {
          'basePly': 1,
          'baseFen': AnalysisSession.fromPgn('1. e4 *').positions.last,
          'sanMoves': ['e5'],
          'annotations': [
            {
              'comments': [note],
            },
          ],
        },
      ],
    }, '{$prose} {$historical} 1. e4 *');
    expect(tree.comments.map((comment) => comment.text), [prose]);
    expect(tree.root.mainline.last.comments!.single.text, note);
    final exported = tree.exportPlayed();
    expect(exported, contains(note));
    expect(RegExp('Analysis after ply 1:').allMatches(exported), hasLength(1));
    expect(exported, isNot(contains(historical)));
    expect(NativeTree.fromJson(tree.toJson()).exportPlayed(), exported);
  });

  for (final (label, pgn, endpoint, selected, full, expected) in [
    (
      'longer mainline',
      '1. e4 e5 (1... c5 2. Nf3 d6 3. d4) 2. Nf3 *',
      null,
      [0, 1, 0],
      true,
      ['e4', 'c5', 'Nf3', 'd6', 'd4'],
    ),
    (
      'later move rank',
      '1. e4 e5 (1... c5 2. Nf3 d6 3. d4) 2. Nf3 *',
      null,
      [0, 1, 0],
      false,
      ['e4', 'c5', 'Nf3', 'd6', 'd4'],
    ),
    (
      'already first unplayed tail',
      '1. e4 e5 2. Nf3 *',
      [0],
      [0, 0, 0],
      true,
      ['e4', 'e5', 'Nf3'],
    ),
    (
      'nested rank keeps endpoint',
      '1. e4 e5 (1... c5 2. Nf3 (2. Nc3 Nc6)) 2. Nf3 *',
      [0],
      [0, 1, 1],
      false,
      ['e4'],
    ),
    (
      'rank from actual nonfirst source',
      '1. e4 e5 (1... c5 2. Nf3) 2. Nf3 Nc6 *',
      [0, 1, 0],
      [0, 0],
      false,
      ['e4', 'e5', 'Nf3', 'Nc6'],
    ),
  ]) {
    test('editable promotion: $label', () {
      final tree = NativeTree.fromPgn(pgn);
      if (endpoint != null) tree.playedPath = tree.readPath(endpoint)!;
      final path = tree.readPath(selected)!;
      tree.promote(path, toMainline: full, editable: true);
      expect(tree.mainline.sanMoves, expected);
      expect(AnalysisSession.fromPgn(tree.exportPlayed()).sanMoves, expected);
      final reopened = NativeTree.fromJson(tree.toJson());
      expect(reopened.mainline.sanMoves, expected);
      expect(reopened.exportPlayed(), tree.exportPlayed());
    });
  }

  test(
    'unambiguous replay restores once and merges source and edited annotations',
    () {
      final source = NativeTree.fromPgn(
        '1. e4 e5 \$2 \$14 {Source note [%clk 0:00:59.123] [%eval -0.25]} '
        '(1... c5 {Retained alternative}) 2. Nf3 {Source tail} *',
      );
      source.root.mainline.elementAt(1).localClockCheckpoint = (reading: null);
      source.root.mainline.last.localClockCheckpoint = (
        reading: (whiteMillis: 59000, blackMillis: 58000),
      );
      var edited = source.copy();
      final anchor = edited.playedPath.truncate(1);
      edited.root.deleteAt(edited.playedPath.truncate(2));
      final parent = edited.root.nodeAt(anchor);
      final replay = edited
          .addMoveAt(anchor, parent.position.parseSan('e5')!)
          .$1!;
      edited.playedPath = replay;
      applyNativeNote(edited.root.branchAt(replay)!, {
        'comments': ['Edited note [%eval 0.75] [%clk 0:00:41.789]'],
        'startingComments': ['Edited prelude'],
        'nags': [4, 15],
      });
      edited.root.branchAt(replay)!.localClockCheckpoint = (
        reading: (whiteMillis: 1, blackMillis: 2),
      );
      String? once;
      for (var reopen = 0; reopen < 3; reopen++) {
        edited.restorePlayedLine(source, edited.playedPath.truncate(1));
        expect(edited.root.mainline.first.children, hasLength(2));
        final moves = edited.playedMoves.toList();
        expect(moves.map((node) => node.sanMove.san), ['e4', 'e5', 'Nf3']);
        expect(
          moves[1].comments!.map((comment) => comment.text).whereType<String>(),
          containsAll(['Source note', 'Edited note']),
        );
        expect(
          RegExp('Edited prelude').allMatches(edited.export()),
          hasLength(1),
        );
        expect(moves[1].nags, [14, 15, 4]);
        expect(moves[1].clock, const Duration(milliseconds: 41789));
        expect(moves[1].localClockCheckpoint, (reading: null));
        expect(moves.last.localClockCheckpoint, (
          reading: (whiteMillis: 59000, blackMillis: 58000),
        ));
        expect(edited.export(), contains('[%eval 0.75]'));
        expect(edited.export(), isNot(contains('[%eval -0.25]')));
        expect(edited.export(), contains('Retained alternative'));
        final normalized = edited.copy().export();
        once ??= normalized;
        expect(normalized, once);
        edited = NativeTree.fromJson(edited.toJson());
      }
      // Exercise the same write/copy boundary as accepting a completed empty
      // rerun: PGN normalizes its cleared quality list to null.
      edited.root.branchAt(edited.playedPath.truncate(2))!.nags = [4];
      final session = AnalysisSession.fromTree(edited);
      PgnAnalysisAnnotations.write(
        edited,
        scores: List.filled(
          session.positions.length,
          const StockfishReview(75, ''),
        ),
        positions: session.positions,
        uciMoves: session.uciMoves,
        classifications: const [],
      );
      expect(edited.playedMoves.elementAt(1).nags, isEmpty);
      edited = edited.copy();
      expect(edited.playedMoves.elementAt(1).nags, isNull);
      edited.restorePlayedLine(source, edited.playedPath.truncate(1));
      expect(edited.playedMoves.elementAt(1).nags, [14]);
      expect(edited.export(), isNot(contains('[%eval -0.25]')));
    },
  );

  for (final missing in [false, true]) {
    test(
      'source replay at capacity preflights only missing suffix: $missing',
      () {
        final source = NativeTree.fromPgn(
          '1. e4 e5 {Source annotation} ${missing ? '2. Nf3' : ''} *',
        );
        final edited = NativeTree.fromPgn('1. e4 e5 {Edited annotation} *');
        final anchor = edited.playedPath.truncate(1);
        fillNativeTree(edited);
        final before = jsonEncode(edited.toJson());
        if (missing) {
          expect(
            () => edited.restorePlayedLine(source, anchor),
            throwsFormatException,
          );
          expect(jsonEncode(edited.toJson()), before);
        } else {
          edited.restorePlayedLine(source, anchor);
          expect(edited.nodeCount, NativeTree.maxNodes);
          expect(edited.mainline.sanMoves, ['e4', 'e5']);
          expect(edited.export(), contains('Source annotation'));
          expect(edited.export(), contains('Edited annotation'));
        }
      },
    );
  }
}
