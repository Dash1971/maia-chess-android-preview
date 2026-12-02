import 'dart:convert';

import 'package:dartchess/dartchess.dart' as dc;
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/node.dart' as nt;
import 'package:maia_chess/src/lichess/model/common/uci.dart';

nt.LocalClockCheckpoint paired(int white, int black) =>
    (reading: (whiteMillis: white, blackMillis: black));
const nt.LocalClockCheckpoint unknown = (reading: null);

void main() {
  test('copy retains paired, unknown and absent readings on root and nested alternatives', () {
    final tree = NativeTree.fromPgn(
      '1. e4 {Main [%clk 0:00:09]} (1. d4 {Side [%clk 0:00:07]} d5) e5 2. Nf3 *',
    );
    final main = tree.root.mainline.toList();
    final side = tree.root.children[1];
    tree.root.localClockCheckpoint = paired(60000, 60001);
    main[0].localClockCheckpoint = unknown;
    main[1].localClockCheckpoint = paired(61001, 61002);
    side.localClockCheckpoint = paired(45001, 38002);
    side.children.single.localClockCheckpoint = unknown;
    final before = tree.export();
    final clone = tree.copy();
    expect(clone.root.localClockCheckpoint, paired(60000, 60001));
    final copied = clone.root.mainline.toList();
    expect(copied[0].localClockCheckpoint, unknown);
    expect(copied[1].localClockCheckpoint, paired(61001, 61002));
    expect(copied[2].localClockCheckpoint, isNull);
    expect(clone.root.children[1].localClockCheckpoint, paired(45001, 38002));
    expect(
      clone.root.children[1].children.single.localClockCheckpoint,
      unknown,
    );
    expect(copied[0].clock, const Duration(seconds: 9));
    expect(clone.root.children[1].clock, const Duration(seconds: 7));
    expect(clone.export(), before);
    expect(clone.playedPath, tree.playedPath);
    expect(copied[1], isNot(same(main[1])));
    copied[1].localClockCheckpoint = paired(1, 2);
    clone.root.localClockCheckpoint = unknown;
    expect(main[1].localClockCheckpoint, paired(61001, 61002));
    expect(tree.root.localClockCheckpoint, paired(60000, 60001));
  });

  test('annotation merge preserves existing paired/unknown readings and fills only absence', () {
    final left = NativeTree.fromPgn('1. e4 {[%clk 0:00:09]} e5 *');
    final right = NativeTree.fromPgn(
      '1. e4 {Imported note [%clk 0:00:03]} e5 *',
    );
    left.root.localClockCheckpoint = paired(50001, 40002);
    left.root.mainline.first.localClockCheckpoint = unknown;
    right.root.localClockCheckpoint = paired(7, 8);
    right.root.mainline.first.localClockCheckpoint = paired(3, 4);
    right.root.mainline.last.localClockCheckpoint = unknown;
    left.root.merge(right.root);
    expect(left.root.localClockCheckpoint, paired(50001, 40002));
    expect(left.root.mainline.first.localClockCheckpoint, unknown);
    expect(left.root.mainline.last.localClockCheckpoint, unknown);
    expect(left.export(), contains('Imported note'));
    expect(
      left.root.mainline.first.comments!.any(
        (c) => c.clock == const Duration(seconds: 3),
      ),
      isTrue,
    );
  });

  for (final deleteSource in [false, true]) {
    test(
      'exact Review source context keeps local readings after promote/delete=$deleteSource',
      () {
        final source = NativeTree.fromPgn(
          '1. e4 {Source [%clk 0:00:09]} '
          '(1. e4 {Other [%clk 0:00:07]} e5) '
          'e5 {Source reply} (1... c5 {Deleted unrelated}) *',
        );
        source.root.localClockCheckpoint = paired(60000, 60001);
        final original = source.root.mainline.toList();
        original[0].localClockCheckpoint = unknown;
        original[1].localClockCheckpoint = paired(61001, 61002);
        final other = source.root.children[1];
        other.localClockCheckpoint = paired(45001, 38002);
        other.children.single.localClockCheckpoint = paired(45001, 37003);
        final edited = source.copy();
        final selected = UciPath.fromId(other.id) + other.children.single.id;
        edited.root.promoteAt(selected, toMainline: true);
        edited.playedPath = selected;
        final selectedCopy = edited.copy();
        expect(
          selectedCopy.root.branchAt(selected)!.localClockCheckpoint,
          paired(45001, 37003),
        );
        expect(selectedCopy.root.children.first.comments!.single.text, 'Other');
        var anchor = source.playedPath;
        if (deleteSource) {
          edited.root.deleteAt(source.playedPath.truncate(1));
          anchor = UciPath.empty;
        }
        final returned = edited.copy()..restorePlayedLine(source, anchor);
        final actual = returned.root.branchesOn(returned.playedPath).toList();
        expect(actual.first.comments!.single.text, 'Source');
        expect(actual.first.clock, const Duration(seconds: 9));
        expect(actual.first.localClockCheckpoint, unknown);
        expect(actual.last.comments!.single.text, 'Source reply');
        expect(actual.last.localClockCheckpoint, paired(61001, 61002));
        expect(returned.root.localClockCheckpoint, paired(60000, 60001));
        final retainedOther = returned.root.children.singleWhere(
          (n) => n.comments!.single.text == 'Other',
        );
        expect(retainedOther.localClockCheckpoint, paired(45001, 38002));
        expect(
          retainedOther.children.single.localClockCheckpoint,
          paired(45001, 37003),
        );
        if (deleteSource) {
          expect(returned.export(), isNot(contains('Deleted unrelated')));
        }
        expect(
          returned.copy().root.mainline.first.localClockCheckpoint,
          unknown,
        );
      },
    );
  }

  testWidgets(
    'wire history follows only the played path and never infers local readings from PGN clocks',
    (tester) async {
      final tree = NativeTree.fromPgn(
        '1. e4 {[%clk 0:00:09]} e5 {Unplayed [%clk 0:00:08]} *',
      );
      tree.playedPath = tree.playedPath.truncate(1);
      tree.root.localClockCheckpoint = paired(60001, 60002);
      tree.root.mainline.first.localClockCheckpoint = unknown;
      tree.root.mainline.last.localClockCheckpoint = paired(1234, 5678);
      final controller = GameController();
      controller.loadGame(
        tree: tree.copy(),
        clockHistory: [
          [60001, 60002],
          null,
        ],
        playerSide: dc.Side.black,
        whiteMillis: 7000,
        blackMillis: 9000,
        incrementMillis: 0,
        timed: true,
        paused: true,
        activated: true,
        savedStatus: 'gameInProgress',
      );
      final encoded = jsonDecode(
        jsonEncode({
          'tree': controller.tree.toJson(),
          'clockHistory': controller.savedClockHistory,
        }),
      ) as Map;
      expect(encoded['clockHistory'], [
        [60001, 60002],
        null,
      ]);
      expect(
        (encoded['tree'] as Map).keys,
        unorderedEquals(['version', 'pgn', 'playedPath']),
      );
      final reopened = NativeTree.fromJson(encoded['tree'] as Map);
      reopened.root.updateAll(
        (node) => expect(node.localClockCheckpoint, isNull),
      );
      expect(reopened.root.mainline.first.clock, const Duration(seconds: 9));
      expect(reopened.root.mainline.last.clock, const Duration(seconds: 8));
      final restored = GameController();
      restored.loadGame(
        tree: reopened,
        clockHistory: encoded['clockHistory'],
        playerSide: dc.Side.black,
        whiteMillis: 7000,
        blackMillis: 9000,
        incrementMillis: 0,
        timed: true,
        paused: true,
        activated: true,
        savedStatus: 'gameInProgress',
      );
      expect(restored.savedClockHistory, [
        [60001, 60002],
        null,
      ]);
      expect(restored.clockAt(1), isNull);
      expect(restored.tree.root.localClockCheckpoint, paired(60001, 60002));
      expect(restored.tree.root.mainline.first.localClockCheckpoint, unknown);
      expect(restored.tree.root.mainline.last.localClockCheckpoint, isNull);
      expect(restored.tree.export(), contains('Unplayed'));
      restored.dispose();
      controller.dispose();
    },
  );
}
