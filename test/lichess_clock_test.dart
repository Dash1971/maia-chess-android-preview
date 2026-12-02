import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/src/lichess/widgets/clock.dart';

void main() {
  test(
    'offline low-time threshold follows the initial time, including drills',
    () {
      for (final (seconds, threshold) in [
        (30, 10),
        (60, 10),
        (79, 10),
        (80, 10),
        (90, 11),
        (180, 22),
        (300, 37),
        (480, 60),
        (3600, 60),
      ]) {
        expect(clockEmergencyThreshold(seconds), Duration(seconds: threshold));
      }
      // A three-minute drill gives Maia 30 additional seconds. Each clock uses
      // its own allowance, rather than sharing the human's warning threshold.
      expect(clockEmergencyThreshold(180), const Duration(seconds: 22));
      expect(clockEmergencyThreshold(210), const Duration(seconds: 26));
    },
  );

  Future<void> showClock(
    WidgetTester tester, {
    int milliseconds = 9000,
    bool active = true,
    ClockTenths? tenths,
    Brightness brightness = Brightness.dark,
    Duration threshold = const Duration(seconds: 10),
    double scale = 1,
    double width = 120,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.green,
            brightness: brightness,
          ),
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: Center(
              child: SizedBox(
                width: width,
                child: Clock(
                  timeLeft: Duration(milliseconds: milliseconds),
                  active: active,
                  clockTenths: tenths,
                  emergencyThreshold: threshold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String display(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(of: find.byType(Clock), matching: find.byType(Text)),
      )
      .textSpan!
      .toPlainText();

  Color background(WidgetTester tester) =>
      (tester
                  .widget<Container>(
                    find
                        .descendant(
                          of: find.byType(Clock),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration)
          .color!;

  for (final brightness in Brightness.values) {
    testWidgets('clock theme, warning boundary and flag: ${brightness.name}', (
      tester,
    ) async {
      await showClock(tester, brightness: brightness, milliseconds: 10001);
      final scheme = Theme.of(tester.element(find.byType(Clock))).colorScheme;
      final style = ClockStyle.defaultStyle(brightness, scheme);
      expect(background(tester), style.activeBackgroundColor);
      await showClock(
        tester,
        brightness: brightness,
        milliseconds: 10001,
        active: false,
      );
      expect(background(tester), style.backgroundColor);
      await showClock(tester, brightness: brightness, milliseconds: 10000);
      expect(background(tester), style.emergencyBackgroundColor);
      await showClock(
        tester,
        brightness: brightness,
        milliseconds: 10000,
        active: false,
      );
      expect(
        background(tester),
        style.emergencyBackgroundColor.withValues(
          alpha: style.emergencyBackgroundColor.a * .5,
        ),
      );
      await showClock(
        tester,
        brightness: brightness,
        milliseconds: 0,
        active: false,
      );
      expect(background(tester), style.emergencyBackgroundColor);
    });
  }

  testWidgets('tenths preferences, hours and paused subsecond display', (
    tester,
  ) async {
    await showClock(tester, milliseconds: 9999);
    expect(display(tester), '0:09.9');
    await showClock(tester, milliseconds: 10000);
    expect(display(tester), '0:10');
    await showClock(tester, milliseconds: 12345, tenths: ClockTenths.always);
    expect(display(tester), '0:12.3');
    await showClock(tester, milliseconds: 3600123, tenths: ClockTenths.always);
    expect(display(tester), '1:00:00');
    await showClock(tester, milliseconds: 999, active: false);
    expect(display(tester), '0:00.99');
    await showClock(
      tester,
      milliseconds: 999,
      active: false,
      tenths: ClockTenths.never,
    );
    expect(display(tester), '0:00');
  });

  testWidgets('large text stays on one line within a narrow player row', (
    tester,
  ) async {
    await showClock(
      tester,
      milliseconds: 3599999,
      tenths: ClockTenths.always,
      scale: 3,
      width: 68,
    );
    expect(tester.takeException(), isNull);
    expect(display(tester), '59:59.9');
    final text = tester.widget<Text>(
      find.descendant(of: find.byType(Clock), matching: find.byType(Text)),
    );
    expect(text.maxLines, 1);
    expect(text.softWrap, false);
    expect(
      MediaQuery.textScalerOf(tester.element(find.byType(Text))).scale(10),
      closeTo(19.4, 0.0001),
    );
  });
}
