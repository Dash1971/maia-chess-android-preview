import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/l10n/app_localizations.dart';

void main() {
  test(
    'analysis time limits inflect singular seconds in English and Spanish',
    () async {
      for (final (code, one, many) in [
        ('en', '1 second per', '2 seconds per'),
        ('es', '1 segundo por', '2 segundos por'),
      ]) {
        final strings = await AppLocalizations.delegate.load(Locale(code));
        expect(strings.analysisQualityDetails('12', 1.0, 1.0), contains(one));
        expect(strings.analysisQualityDetails('12', 2, 3), contains(many));
      }
      final german = await AppLocalizations.delegate.load(const Locale('de'));
      expect(german.analysisQualityDetails('12', 0.5, 3), contains('0,5 s'));
      for (final code in ['en', 'de', 'fr', 'es', 'pt']) {
        final strings = await AppLocalizations.delegate.load(Locale(code));
        expect(strings.drillClockSummary, contains('30\u00a0s'));
        expect(strings.drillInitialTimeSeconds, isNot(strings.seconds));
      }
    },
  );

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
