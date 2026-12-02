import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';

void main() {
  for (final (code, singular, plural) in [
    ('pt', 'lance', 'lances'),
    ('hi', 'चाल', 'चालें'),
  ]) {
    test('$code drill counts use plural for a fresh zero-move drill', () async {
      final strings = await AppLocalizations.delegate.load(Locale(code));
      expect(strings.drillMoveCount(0), '0 $plural');
      expect(strings.drillMoveCount(1), '1 $singular');
      expect(strings.drillMoveCount(2), '2 $plural');
    });
  }
}
