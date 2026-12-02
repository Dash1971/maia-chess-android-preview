import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/src/lichess/model/common/local_game_clock.dart';

class ManualWatch extends Stopwatch {
  ManualWatch([this.millis = 0]);
  int millis;
  @override
  int get elapsedMilliseconds => millis;
}

List<int> pair(ClockSnapshot clock) => [clock.whiteMillis, clock.blackMillis];

void main() {
  testWidgets(
    'normal start charges time before the first move and adds increment',
    (tester) async {
      final watches = <ManualWatch>[];
      final clock = LocalGameClock(
        clockFactory: () {
          final watch = ManualWatch(17);
          watches.add(watch);
          return watch;
        },
        onFlag: (_) => fail('unexpected flag'),
      );
      clock.setupClock(
        whiteMillis: 60000,
        blackMillis: 60000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
      );
      expect(pair(clock.value), [60000, 60000]);
      clock.resume(Side.white);
      expect(pair(clock.value), [59983, 60000]);
      expect(clock.value.activeClock, Side.white);
      expect(clock.switchSide(newSideToMove: Side.black), isTrue);
      expect(pair(clock.committedSnapshot), [61983, 60000]);
      expect(pair(clock.value), [61983, 59983]);
      expect(watches, hasLength(2));
      await tester.pump(const Duration(seconds: 1));
      expect(pair(clock.value), [61983, 59983]);
      expect(pair(clock.committedSnapshot), [61983, 60000]);
      clock.dispose();
    },
  );

  testWidgets(
    'ticks publish monotonic readings every 200 ms without double charge',
    (tester) async {
      final watch = ManualWatch();
      final clock = LocalGameClock(
        clockFactory: () => watch,
        onFlag: (_) => fail('unexpected flag'),
      );
      clock.setupClock(
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 0,
        enabled: true,
        turn: Side.black,
        paused: false,
      );
      watch.millis = 1234;
      await tester.pump(const Duration(milliseconds: 199));
      expect(pair(clock.value), [5000, 7000]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(pair(clock.value), [5000, 5766]);
      await tester.pump(const Duration(seconds: 1));
      expect(pair(clock.value), [5000, 5766]);
      watch.millis = 1500;
      await tester.pump(const Duration(milliseconds: 200));
      expect(pair(clock.value), [5000, 5500]);
      clock.dispose();
    },
  );

  testWidgets(
    'drill inspection has no running watch; its first move gets increment',
    (tester) async {
      var created = 0;
      final clock = LocalGameClock(
        clockFactory: () {
          created++;
          return ManualWatch(17);
        },
        onFlag: (_) => fail('unexpected flag'),
      );
      clock.setupClock(
        whiteMillis: 30000,
        blackMillis: 60000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
        activated: false,
      );
      clock.resume(Side.white);
      await tester.pump(const Duration(minutes: 1));
      expect(pair(clock.value), [30000, 60000]);
      expect(clock.value.activeClock, isNull);
      expect(created, 0);
      expect(clock.switchSide(newSideToMove: Side.black), isTrue);
      expect(clock.activated, isTrue);
      expect(pair(clock.committedSnapshot), [32000, 60000]);
      expect(pair(clock.value), [32000, 59983]);
      expect(created, 1);
      clock.dispose();
    },
  );

  for (final (penalty, expected) in [(null, 6000), (100, 6900)]) {
    testWidgets(
      'premove charge $penalty preserves elapsed/penalty accounting',
      (tester) async {
        final clock = LocalGameClock(
          clockFactory: () => ManualWatch(1000),
          onFlag: (_) => fail('unexpected flag'),
        );
        clock.setupClock(
          whiteMillis: 5000,
          blackMillis: 7000,
          incrementMillis: 2000,
          enabled: true,
          turn: Side.white,
          paused: false,
        );
        expect(
          clock.switchSide(
            newSideToMove: Side.black,
            premoveChargeMillis: penalty,
          ),
          isTrue,
        );
        expect(pair(clock.committedSnapshot), [expected, 7000]);
        clock.dispose();
      },
    );
  }

  testWidgets(
    'flagged commit returns false before increment and reports once',
    (tester) async {
      final flags = <Side>[];
      final clock = LocalGameClock(
        clockFactory: () => ManualWatch(5000),
        onFlag: flags.add,
      );
      clock.setupClock(
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
        paused: false,
      );
      expect(clock.switchSide(newSideToMove: Side.black), isFalse);
      expect(pair(clock.committedSnapshot), [0, 7000]);
      expect(flags, [Side.white]);
      clock.resume(Side.white);
      expect(clock.switchSide(newSideToMove: Side.black), isFalse);
      await tester.pump(const Duration(seconds: 1));
      expect(flags, [Side.white]);
      clock.dispose();
    },
  );

  testWidgets(
    'pause at zero retains the reading; resume adjudicates the flag',
    (tester) async {
      final flags = <Side>[];
      final clock = LocalGameClock(
        clockFactory: () => ManualWatch(5000),
        onFlag: flags.add,
      );
      clock.setupClock(
        whiteMillis: 7000,
        blackMillis: 5000,
        incrementMillis: 0,
        enabled: true,
        turn: Side.black,
        paused: false,
      );
      clock.pause();
      expect(pair(clock.value), [7000, 0]);
      expect(flags, isEmpty);
      expect(clock.value.activeClock, isNull);
      clock.resume(Side.black);
      expect(flags, [Side.black]);
      clock.dispose();
    },
  );

  testWidgets('the periodic deadline flags once and disposal cancels ticks', (
    tester,
  ) async {
    final watch = ManualWatch();
    final flags = <Side>[];
    final clock = LocalGameClock(clockFactory: () => watch, onFlag: flags.add);
    clock.setupClock(
      whiteMillis: 5000,
      blackMillis: 7000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.white,
      paused: false,
    );
    watch.millis = 5000;
    await tester.pump(const Duration(milliseconds: 199));
    expect(flags, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(flags, [Side.white]);
    expect(pair(clock.value), [0, 7000]);
    expect(clock.value.activeClock, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(flags, [Side.white]);
    clock.setupClock(
      whiteMillis: 9000,
      blackMillis: 8000,
      incrementMillis: 0,
      enabled: true,
      turn: Side.black,
      paused: false,
    );
    clock.dispose();
    watch.millis = 99999;
    await tester.pump(const Duration(seconds: 1));
    expect(flags, [Side.white]);
  });

  testWidgets(
    'pause/resume use a fresh watch and publish equal-time phase changes',
    (tester) async {
      final clock = LocalGameClock(
        clockFactory: () => ManualWatch(),
        onFlag: (_) => fail('unexpected flag'),
      );
      clock.setupClock(
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 0,
        enabled: true,
        turn: Side.white,
      );
      final active = <Side?>[];
      clock.addListener(() => active.add(clock.value.activeClock));
      clock.resume(Side.white);
      clock.pause();
      clock.resume(Side.white);
      expect(active, [Side.white, null, Side.white]);
      expect(pair(clock.value), [5000, 7000]);
      clock.dispose();
    },
  );

  testWidgets('natural ending freezes the paired increment checkpoint', (
    tester,
  ) async {
    final clock = LocalGameClock(
      clockFactory: () => ManualWatch(17),
      onFlag: (_) => fail('unexpected flag'),
    );
    clock.setupClock(
      whiteMillis: 60000,
      blackMillis: 60000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.white,
      paused: false,
    );
    expect(clock.switchSide(newSideToMove: Side.black), isTrue);
    clock.stop();
    expect(pair(clock.value), [61983, 60000]);
    expect(clock.value.activeClock, isNull);
    await tester.pump(const Duration(minutes: 1));
    expect(pair(clock.value), [61983, 60000]);
    clock.dispose();
  });

  testWidgets(
    'restore resets a previous flag and restores an exact paired snapshot',
    (tester) async {
      final flags = <Side>[];
      final clock = LocalGameClock(
        clockFactory: () => ManualWatch(17),
        onFlag: flags.add,
      );
      clock.setupClock(
        whiteMillis: 0,
        blackMillis: 7000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
      );
      clock.resume(Side.white);
      expect(flags, [Side.white]);
      clock.setupClock(
        whiteMillis: 30000,
        blackMillis: 60000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.black,
      );
      expect(pair(clock.committedSnapshot), [30000, 60000]);
      clock.resume(Side.black);
      expect(clock.switchSide(newSideToMove: Side.white), isTrue);
      expect(pair(clock.committedSnapshot), [30000, 61983]);
      expect(flags, [Side.white]);
      clock.dispose();
    },
  );

  testWidgets(
    'unlimited games activate on a move without creating a watch or timer',
    (tester) async {
      final clock = LocalGameClock(
        clockFactory: () => throw StateError('unlimited watch'),
        onFlag: (_) => fail('unlimited flag'),
      );
      clock.setupClock(
        whiteMillis: 0,
        blackMillis: 0,
        incrementMillis: 2000,
        enabled: false,
        turn: Side.black,
        activated: false,
      );
      clock.resume(Side.black);
      expect(clock.switchSide(newSideToMove: Side.white), isTrue);
      expect(clock.activated, isTrue);
      expect(pair(clock.value), [0, 0]);
      expect(clock.value.activeClock, isNull);
      clock.dispose();
    },
  );
}
