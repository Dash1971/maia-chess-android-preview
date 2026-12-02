import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';
import 'package:maia_chess/src/lichess/model/common/uci.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'duplicate IDs keep native base bytes and two-unit paths at boundaries',
    () {
      final bases = [
        UciCharPair.fromUci('e2e4'),
        UciCharPair.fromUci('a7b8q'),
        UciCharPair.fromUci('N@f3'),
        for (final from in [0, 63])
          for (final to in [0, 255])
            UciCharPair(
              String.fromCharCode(35 + from),
              String.fromCharCode(to),
            ),
      ];
      for (final base in bases) {
        expect(UciCharPair.disambiguated(base, 0), base);
        expect(UciCharPair.disambiguated(base, -1), base);
        expect(base.basePair, base);
        for (final index in [1, 24, 25, 31, 32, 255, 256, 20000, 184900]) {
          final id = UciCharPair.disambiguated(base, index);
          expect(id.toString().length, 2, reason: 'duplicate $index');
          expect(
            id.toString().codeUnits.every((c) => c >= 0x100 && c < 0xD800),
            isTrue,
          );
          expect(id.basePair, base);
          expect(UciCharPair.disambiguated(id, index), id);
          expect(
            UciCharPair.fromStringId(
              jsonDecode(jsonEncode(id.toString())) as String,
            ),
            id,
          );
          final path = UciPath.fromIds([base, id]);
          expect(path.size, 2);
          expect(path[1], id);
          expect(path.tail.head!.basePair, base);
        }
        expect(() => UciCharPair.disambiguated(base, 184901), throwsRangeError);
      }
    },
  );

  test(
    'all duplicate indices allowed by a 20,000-node PGN have unique IDs',
    () {
      final bases = ['a1a2', 'h8h7', 'a7a8q', 'P@e4'].map(UciCharPair.fromUci);
      final allIds = <String>{};
      for (final base in bases) {
        expect(allIds.add(base.toString()), isTrue);
        for (var index = 1; index <= 20000; index++) {
          final id = UciCharPair.disambiguated(base, index);
          expect(
            allIds.add(id.toString()),
            isTrue,
            reason: '$base duplicate $index',
          );
          expect(id.basePair, base);
        }
      }
    },
  );

  for (final count in [26, 33]) {
    test(
      '$count identical moves preserve exact note and clock through native mutation and disk restore',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'maia-node-identity-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final alternatives = [
          for (var i = 1; i < count; i++)
            '(1. e4 {context$i [%clk 0:00:${i + 1}]})',
        ].join(' ');
        var tree = NativeTree.fromPgn(
          '1. e4 {context0 [%clk 0:00:01]} $alternatives *',
        );
        final selected = tree.root.children.last;
        final selectedPath = UciPath.fromId(selected.id);
        tree.playedPath = selectedPath;
        tree.root.promoteAt(selectedPath, toMainline: true);
        tree.root.deleteAt(UciPath.fromId(tree.root.children[count ~/ 2].id));
        final removedNote = 'context${count ~/ 2 - 1}';
        final expectedNotes = {
          for (var i = 0; i < count; i++)
            if ('context$i' != removedNote) 'context$i',
        };
        void check(NativeTree value, UciPath path) {
          expect(value.root.children, hasLength(count - 1));
          expect(
            value.root.children.map((n) => n.id).toSet(),
            hasLength(count - 1),
          );
          expect(
            value.root.children.map((n) => n.comments!.single.text).toSet(),
            expectedNotes,
          );
          final actual = value.root.branchAt(path)!;
          expect(actual.comments!.single.text, 'context${count - 1}');
          expect(actual.clock, Duration(seconds: count));
          expect(actual, same(value.root.children.first));
        }

        check(tree, selectedPath);
        check(tree.copy(), selectedPath); // A copy preserves live caller paths.
        final repository = SessionRepository(directory);
        for (var round = 0; round < 3; round++) {
          final currentPath = tree.canonicalPath(tree.playedPath);
          await repository.save({
            'schema': 2,
            'type': 'analysis',
            'session': AnalysisSession.fromTree(tree).toJson(),
            'tree': tree.toJson(),
            'currentPath': currentPath.value,
          });
          final loaded = (await SessionRepository(directory).load())!;
          tree = NativeTree.fromJson(loaded['tree'] as Map);
          check(tree, tree.playedPath);
          check(tree, tree.readPath(loaded['currentPath'])!);
          final played = NativeTree.fromPgn(tree.exportPlayed());
          expect(
            played.root.mainline.single.comments!.single.text,
            'context${count - 1}',
          );
          expect(played.root.mainline.single.clock, Duration(seconds: count));
        }
      },
    );
  }
}
