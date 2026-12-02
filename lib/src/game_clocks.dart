part of '../main.dart';

/// Unknown entries keep their ply rather than shifting later snapshots forward.
List<ClockSnapshot?> restoreClockHistory(Object? saved, int positions) {
  final entries = saved is List ? saved : const [];
  return List.generate(positions, (ply) {
    final entry = ply < entries.length ? entries[ply] : null;
    if (entry is! List || entry.length != 2) return null;
    final white = entry[0];
    final black = entry[1];
    if (white is! int || black is! int || white < 0 || black < 0) return null;
    return ClockSnapshot(white, black);
  });
}

class PgnClockExporter {
  static final RegExp _clockTag = RegExp(r'\s*\[%clk\s+[^\]]+\]');

  /// Clock tags belong only to the played main line. If a played move becomes
  /// a takeback variation, retain its human annotations but remove clock data.
  static Map<String, dynamic> withoutClockTags(
    Map<String, dynamic> annotation,
  ) {
    final result = Map<String, dynamic>.of(annotation);
    for (final key in const ['comments', 'startingComments']) {
      final values = (result[key] as List?)?.cast<String>();
      if (values == null) continue;
      final cleaned = values
          .map((text) => text.replaceAll(_clockTag, '').trim())
          .where((text) => text.isNotEmpty)
          .toList(growable: false);
      if (cleaned.isEmpty) {
        result.remove(key);
      } else {
        result[key] = cleaned;
      }
    }
    return result;
  }

  /// Annotate only played moves. Imported clock tags are authoritative.
  static String export(
    String pgn, {
    required List<ClockSnapshot?> history,
    int? baseSeconds,
    int incrementSeconds = 0,
  }) {
    if (baseSeconds == null) return pgn;
    final tree = NativeTree.fromPgn(pgn);
    annotate(
      tree,
      history: history,
      baseSeconds: baseSeconds,
      incrementSeconds: incrementSeconds,
    );
    return tree.export();
  }

  static void annotate(
    NativeTree tree, {
    required List<ClockSnapshot?> history,
    int? baseSeconds,
    int incrementSeconds = 0,
  }) {
    if (baseSeconds == null) return;
    tree.headers.putIfAbsent(
      'TimeControl',
      () => '$baseSeconds+$incrementSeconds',
    );
    var ply = 0;
    for (final branch in tree.root.branchesOn(tree.playedPath)) {
      final snapshot = ++ply < history.length ? history[ply] : null;
      if (snapshot != null && branch.clock == null) {
        final millis = branch.position.turn == dc.Side.black
            ? snapshot.whiteMillis
            : snapshot.blackMillis;
        branch.comments = [
          ...?branch.comments,
          dc.PgnComment(clock: Duration(milliseconds: max(0, millis))),
        ];
      }
    }
  }
}
