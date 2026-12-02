import 'package:chess/chess.dart' as chess;
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/main.dart';

void main() {
  test('stale target cannot add a phantom Maia capture after a scan', () {
    const original = 'k7/8/8/3pP3/8/8/8/4K3 w - d6 17 42';
    const scanned = 'k7/8/8/4P3/8/8/8/4K3';
    final draft = BoardEditorDraft(original)..load(scanned);
    expect(draft.enPassant, 'd6'); // Preserve the reference's editor selection.
    // Reproduce the review finding using the actual Maia move generator.
    final unsafe = chess.Chess.fromFEN('$scanned w - d6 17 42');
    expect(unsafe.moves(), contains('exd6'));
    expect(
      draft.fen,
      '$scanned w - d6 17 42',
    ); // Copy/Share match the raw editor.
    expect(draft.validatedFen(), '$scanned w - - 17 42');
    expect(
      chess.Chess.fromFEN(draft.validatedFen()).moves(),
      isNot(contains('exd6')),
    );
  });

  for (final fen in [
    'k7/8/8/3pP3/8/8/8/4K3 w - d6 17 42',
    '4k3/8/8/8/3pP3/8/8/4K3 b - e3 17 42',
  ]) {
    test('legal en passant survives placement-only loading: $fen', () {
      final draft = BoardEditorDraft(fen)..load(fen.split(' ').first);
      expect(draft.fen, fen);
      expect(draft.validatedFen(), fen);
    });
  }

  for (final fen in [
    'k7/8/8/3p4/8/8/8/4K3 w - d6 17 42', // No capturing pawn.
    'k3r3/8/8/3pP3/8/8/8/4K3 w - d6 17 42', // Capture would expose the king.
    'k7/8/8/3pP3/8/8/8/4K3 b - d6 17 42', // Wrong side/rank.
  ]) {
    test(
      'inapplicable en passant is omitted while the draft stays editable: $fen',
      () {
        final draft = BoardEditorDraft(fen);
        expect(draft.enPassant, 'd6');
        expect(draft.fen, fen);
        expect(draft.validatedFen().split(' ')[3], '-');
        expect(draft.fen.split(' ').skip(4), ['17', '42']);
      },
    );
  }

  test(
    'incomplete draft keeps raw metadata but cannot reach analysis or play',
    () {
      final draft = BoardEditorDraft('8/8/8/3pP3/8/8/8/4K3 w - d6 17 42');
      expect(draft.fen.split(' ')[3], 'd6');
      expect(draft.validatedFen, throwsA(anything));
    },
  );
}
