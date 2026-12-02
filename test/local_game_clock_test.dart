import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maia_chess/src/lichess/model/common/local_game_clock.dart';

class ManualWatch extends Stopwatch {
  Duration time = Duration.zero;
  int resets = 0;
  @override
  Duration get elapsed => time;
  @override
  int get elapsedMilliseconds => time.inMilliseconds;
  @override
  void reset() {
    time = Duration.zero;
    resets++;
  }
}

List<int> pair(ClockSnapshot clock) => [clock.whiteMillis, clock.blackMillis];

void main() {
  testWidgets('normal first move is free and receives no increment', (
    tester,
  ) async {
    final watch = ManualWatch();
    var created = 0;
    final clock = LocalGameClock(
      clockFactory: () {
        created++;
        return watch;
      },
      onFlag: (_) => fail('flag'),
    );
    clock.setupClock(
      whiteMillis: 60000,
      blackMillis: 60000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.white,
    );
    clock.resume(Side.white);
    await tester.pump(const Duration(minutes: 1));
    expect(pair(clock.value), [60000, 60000]);
    expect(clock.value.activeClock, isNull);
    expect(watch.isRunning, isFalse);
    expect(clock.switchSide(newSideToMove: Side.black), isTrue);
    expect(pair(clock.committedSnapshot), [60000, 60000]);
    expect(clock.value.activeClock, Side.black);
    watch.time = const Duration(milliseconds: 17);
    expect(clock.switchSide(newSideToMove: Side.white), isTrue);
    expect(pair(clock.committedSnapshot), [60000, 61983]);
    expect(created, 1);
    clock.dispose();
  });

  testWidgets('100 ms ticks flush/reset one watch and retain fractional time', (
    tester,
  ) async {
    final watch = ManualWatch();
    final clock = LocalGameClock(
      clockFactory: () => watch,
      onFlag: (_) => fail('flag'),
    );
    clock.setupClock(
      whiteMillis: 5000,
      blackMillis: 7000,
      incrementMillis: 0,
      enabled: true,
      turn: Side.black,
      paused: false,
      activated: true,
    );
    watch.time = const Duration(microseconds: 1234500);
    await tester.pump(const Duration(milliseconds: 99));
    expect(pair(clock.value), [5000, 7000]);
    final before = watch.resets;
    await tester.pump(const Duration(milliseconds: 1));
    expect(watch.resets, before + 1);
    expect(watch.time, Duration.zero);
    expect(pair(clock.value), [5000, 5765]);
    watch.time = const Duration(microseconds: 500);
    await tester.pump(const Duration(milliseconds: 100));
    expect(pair(clock.value), [5000, 5765]);
    await tester.pump(const Duration(seconds: 1));
    expect(pair(clock.value), [5000, 5765]);
    clock.dispose();
  });

  testWidgets('drill inspection is free and its first move gets increment', (
    tester,
  ) async {
    final clock = LocalGameClock(onFlag: (_) => fail('flag'));
    clock.setupClock(
      whiteMillis: 30000,
      blackMillis: 60000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.white,
    );
    clock.resume(Side.white);
    await tester.pump(const Duration(minutes: 1));
    expect(pair(clock.value), [30000, 60000]);
    expect(clock.value.activeClock, isNull);
    expect(
      clock.switchSide(newSideToMove: Side.black, addIncrement: true),
      isTrue,
    );
    expect(pair(clock.committedSnapshot), [32000, 60000]);
    expect(clock.activated, isTrue);
    clock.dispose();
  });

  for (final (penalty, expected) in [(null, 5500), (100, 5700)]) {
    testWidgets('premove charge $penalty after ticks and a paused interval', (
      tester,
    ) async {
      final watch = ManualWatch();
      final clock = LocalGameClock(
        clockFactory: () => watch,
        onFlag: (_) => fail('flag'),
      );
      clock.setupClock(
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
        paused: false,
        activated: true,
      );
      watch.time = const Duration(milliseconds: 1000);
      await tester.pump(const Duration(milliseconds: 100));
      watch.time = const Duration(milliseconds: 200);
      clock.pause();
      expect(pair(clock.value), [3800, 7000]);
      clock.resume(Side.white);
      watch.time = const Duration(milliseconds: 300);
      expect(
        clock.switchSide(
          newSideToMove: Side.black,
          premoveChargeMillis: penalty,
        ),
        isTrue,
      );
      expect(pair(clock.committedSnapshot), [expected, 7000]);
      clock.dispose();
    });
  }

  for (final allowance in [99, 100, 101]) {
    testWidgets(
      'fixed premove boundary $allowance ms is checked before elapsed flag',
      (tester) async {
        final watch = ManualWatch();
        final flags = <Side>[];
        final clock = LocalGameClock(
          clockFactory: () => watch,
          onFlag: flags.add,
        );
        clock.setupClock(
          whiteMillis: allowance,
          blackMillis: 7000,
          incrementMillis: 2000,
          enabled: true,
          turn: Side.white,
          paused: false,
          activated: true,
        );
        watch.time = const Duration(seconds: 5);
        expect(
          clock.switchSide(newSideToMove: Side.black, premoveChargeMillis: 100),
          allowance > 100,
        );
        expect(pair(clock.committedSnapshot), [
          allowance > 100 ? 2001 : 0,
          7000,
        ]);
        expect(flags, allowance > 100 ? isEmpty : [Side.white]);
        clock.dispose();
      },
    );
  }

  testWidgets(
    'fixed premove refunds earlier ticks but cannot revive an existing flag',
    (tester) async {
      final watch = ManualWatch();
      final flags = <Side>[];
      final clock = LocalGameClock(
        clockFactory: () => watch,
        onFlag: flags.add,
      );
      clock.setupClock(
        whiteMillis: 5000,
        blackMillis: 7000,
        incrementMillis: 2000,
        enabled: true,
        turn: Side.white,
        paused: false,
        activated: true,
      );
      watch.time = const Duration(milliseconds: 1200);
      await tester.pump(const Duration(milliseconds: 100));
      watch.time = const Duration(seconds: 10);
      expect(
        clock.switchSide(newSideToMove: Side.black, premoveChargeMillis: 100),
        isTrue,
      );
      expect(pair(clock.committedSnapshot), [6900, 7000]);
      watch.time = const Duration(seconds: 7);
      await tester.pump(const Duration(milliseconds: 100));
      expect(flags, [Side.black]);
      expect(
        clock.switchSide(newSideToMove: Side.white, premoveChargeMillis: 100),
        isFalse,
      );
      expect(flags, [Side.black]);
      clock.dispose();
    },
  );

  testWidgets('move deadline flags before increment and reports once', (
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
      activated: true,
    );
    watch.time = const Duration(milliseconds: 5000);
    expect(clock.switchSide(newSideToMove: Side.black), isFalse);
    expect(pair(clock.committedSnapshot), [0, 7000]);
    expect(flags, [Side.white]);
    clock.resume(Side.white);
    clock.checkFlag();
    expect(clock.switchSide(newSideToMove: Side.black), isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(flags, [Side.white]);
    clock.dispose();
  });

  testWidgets('pause flushes the fraction of a tick and flags at zero', (
    tester,
  ) async {
    final watch = ManualWatch();
    final flags = <Side>[];
    final clock = LocalGameClock(clockFactory: () => watch, onFlag: flags.add);
    clock.setupClock(
      whiteMillis: 7000,
      blackMillis: 5000,
      incrementMillis: 0,
      enabled: true,
      turn: Side.black,
      paused: false,
      activated: true,
    );
    watch.time = const Duration(milliseconds: 5000);
    clock.pause();
    expect(pair(clock.value), [7000, 0]);
    expect(flags, [Side.black]);
    expect(clock.value.activeClock, isNull);
    clock.resume(Side.black);
    expect(flags, [Side.black]);
    clock.dispose();
  });

  testWidgets('periodic flag, restored pair and disposal', (tester) async {
    final watch = ManualWatch();
    final flags = <Side>[];
    final clock = LocalGameClock(clockFactory: () => watch, onFlag: flags.add);
    clock.setupClock(
      whiteMillis: 5000,
      blackMillis: 7000,
      incrementMillis: 0,
      enabled: true,
      turn: Side.white,
      paused: false,
      activated: true,
    );
    watch.time = const Duration(milliseconds: 5000);
    await tester.pump(const Duration(milliseconds: 99));
    expect(flags, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(flags, [Side.white]);
    clock.setupClock(
      whiteMillis: 30000,
      blackMillis: 60000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.black,
    );
    expect(clock.flagSide, isNull);
    expect(pair(clock.value), [30000, 60000]);
    clock.resume(Side.black, activated: true);
    watch.time = const Duration(milliseconds: 17);
    expect(clock.switchSide(newSideToMove: Side.white), isTrue);
    expect(pair(clock.committedSnapshot), [30000, 61983]);
    clock.dispose();
    watch.time = const Duration(days: 1);
    await tester.pump(const Duration(seconds: 1));
    expect(flags, [Side.white]);
  });

  testWidgets('equal-time phase changes notify without ticking the board', (
    tester,
  ) async {
    final watch = ManualWatch();
    final clock = LocalGameClock(
      clockFactory: () => watch,
      onFlag: (_) => fail('flag'),
    );
    clock.setupClock(
      whiteMillis: 5000,
      blackMillis: 7000,
      incrementMillis: 0,
      enabled: true,
      turn: Side.white,
      activated: true,
    );
    final phases = <Side?>[];
    clock.addListener(() => phases.add(clock.value.activeClock));
    clock.resume(Side.white);
    clock.pause();
    clock.resume(Side.white);
    expect(phases, [Side.white, null, Side.white]);
    expect(pair(clock.value), [5000, 7000]);
    clock.dispose();
  });

  testWidgets('natural ending freezes the post-increment pair', (tester) async {
    final watch = ManualWatch();
    final clock = LocalGameClock(
      clockFactory: () => watch,
      onFlag: (_) => fail('flag'),
    );
    clock.setupClock(
      whiteMillis: 60000,
      blackMillis: 60000,
      incrementMillis: 2000,
      enabled: true,
      turn: Side.white,
      paused: false,
      activated: true,
    );
    watch.time = const Duration(milliseconds: 17);
    expect(clock.switchSide(newSideToMove: Side.black), isTrue);
    watch.time = const Duration(milliseconds: 99);
    clock.stop();
    expect(pair(clock.value), [61983, 60000]);
    expect(clock.value.activeClock, isNull);
    await tester.pump(const Duration(minutes: 1));
    expect(pair(clock.value), [61983, 60000]);
    clock.dispose();
  });

  testWidgets('unlimited games remain untimed', (tester) async {
    final clock = LocalGameClock(onFlag: (_) => fail('unlimited flag'));
    clock.setupClock(
      whiteMillis: 0,
      blackMillis: 0,
      incrementMillis: 2000,
      enabled: false,
      turn: Side.black,
    );
    clock.resume(Side.black);
    expect(clock.switchSide(newSideToMove: Side.white), isTrue);
    expect(clock.activated, isTrue);
    expect(pair(clock.value), [0, 0]);
    expect(clock.value.activeClock, isNull);
    clock.dispose();
  });
}
