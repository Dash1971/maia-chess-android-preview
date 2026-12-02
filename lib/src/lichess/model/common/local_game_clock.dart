// Ported from Lichess Mobile d675ab834b246d1fffdb8b4e7ee770738929533d.
// GPL-3.0; source and adaptation inventory: ../../UPSTREAM.md.

import 'dart:async';
import 'dart:math';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';

/// A paired reading. [activeClock] is presentation state, never saved history.
class ClockSnapshot {
  const ClockSnapshot(this.whiteMillis, this.blackMillis, {this.activeClock});

  final int whiteMillis;
  final int blackMillis;
  final Side? activeClock;
}

/// The one clock of a locally played game.
///
/// Retains upstream's setup/switch/pause/resume ownership. Maia keeps its current
/// 200 ms presentation cadence, a fresh injected watch per turn/resume, normal
/// start timing, and a drill's inspection period and first-move increment.
/// Ticks publish derived readings; they never repeatedly deduct/reset elapsed
/// time or notify a game/board listener.
class LocalGameClock extends ValueNotifier<ClockSnapshot> {
  LocalGameClock({Stopwatch Function()? clockFactory, required this.onFlag})
    : _clockFactory = clockFactory ?? Stopwatch.new,
      super(const ClockSnapshot(0, 0));

  final Stopwatch Function() _clockFactory;
  final void Function(Side) onFlag;
  Stopwatch? _watch;
  Timer? _updateTimer;
  int _whiteMillis = 0, _blackMillis = 0, _incrementMillis = 0;
  Side _turn = Side.white;
  Side? _flagSide;
  bool _enabled = false, _activated = true, _paused = true;

  bool get enabled => _enabled;
  bool get activated => _activated;
  bool get paused => _paused;
  int get incrementMillis => _incrementMillis;
  Side? get flagSide => _flagSide;
  Side? get activeClock =>
      _enabled && _activated && !_paused && _flagSide == null ? _turn : null;

  /// Baselines after the mover's increment, before charging the next watch.
  ClockSnapshot get committedSnapshot =>
      ClockSnapshot(_whiteMillis, _blackMillis);

  void setupClock({
    required int whiteMillis,
    required int blackMillis,
    required int incrementMillis,
    required bool enabled,
    required Side turn,
    bool paused = true,
    bool activated = true,
  }) {
    _updateTimer?.cancel();
    _watch?.stop();
    _whiteMillis = max(0, whiteMillis);
    _blackMillis = max(0, blackMillis);
    _incrementMillis = incrementMillis;
    _enabled = enabled;
    _turn = turn;
    _paused = paused;
    _activated = activated;
    _flagSide = null;
    _watch = enabled && activated && !paused
        ? (_clockFactory()..start())
        : null;
    _ensureTimer();
    _publish();
  }

  int liveMillis(Side side) {
    final base = side == Side.white ? _whiteMillis : _blackMillis;
    return activeClock == side && _watch != null
        ? max(0, base - _watch!.elapsedMilliseconds)
        : base;
  }

  /// Commit the current mover before a move is added to the native tree.
  ///
  /// Only an enabled premove penalty supplies [premoveChargeMillis] (100).
  /// Penalty-off premoves retain the ordinary elapsed-time accounting.
  bool switchSide({required Side newSideToMove, int? premoveChargeMillis}) {
    if (_paused || _flagSide != null) return false;
    assert(newSideToMove != _turn);
    _activated = true;
    if (!_enabled) {
      _turn = newSideToMove;
      _publish();
      return true;
    }
    final mover = _turn;
    final base = mover == Side.white ? _whiteMillis : _blackMillis;
    final remaining = premoveChargeMillis == null
        ? liveMillis(mover)
        : base - premoveChargeMillis;
    if (remaining <= 0) {
      _flag(mover);
      return false;
    }
    if (mover == Side.white) {
      _whiteMillis = remaining + _incrementMillis;
    } else {
      _blackMillis = remaining + _incrementMillis;
    }
    _watch?.stop();
    _turn = newSideToMove;
    _watch = _clockFactory()..start();
    _publish();
    return true;
  }

  /// Captures elapsed time without adjudicating a flag during suspension.
  void pause() {
    _whiteMillis = liveMillis(Side.white);
    _blackMillis = liveMillis(Side.black);
    _watch?.stop();
    _watch = null;
    _paused = true;
    _publish();
  }

  void resume(Side turn, {bool? activated}) {
    if (_flagSide != null) return;
    _turn = turn;
    _activated = activated ?? _activated;
    _paused = false;
    _watch?.stop();
    _watch = _enabled && _activated ? (_clockFactory()..start()) : null;
    _ensureTimer();
    _tick();
    _publish();
  }

  /// A natural ending freezes committed baselines, including the increment.
  /// It must not charge the next side's newly created watch.
  void stop({bool captureElapsed = false}) {
    if (captureElapsed) {
      _whiteMillis = liveMillis(Side.white);
      _blackMillis = liveMillis(Side.black);
    }
    _watch?.stop();
    _watch = null;
    _paused = true;
    _updateTimer?.cancel();
    _updateTimer = null;
    _publish();
  }

  void _ensureTimer() {
    if (!_enabled || _updateTimer?.isActive == true) return;
    _updateTimer = Timer.periodic(
      const Duration(milliseconds: 200),
      (_) => _tick(),
    );
  }

  void _tick() {
    if (activeClock == null) return;
    if (liveMillis(_turn) <= 0) {
      _flag(_turn);
    } else {
      _publish();
    }
  }

  /// Recheck before an ending command, rather than granting a draw/resignation
  /// after a deadline that fell between presentation ticks.
  void checkFlag() => _tick();

  void _flag(Side side) {
    if (_flagSide != null) return;
    if (side == Side.white) {
      _whiteMillis = 0;
    } else {
      _blackMillis = 0;
    }
    _flagSide = side;
    stop();
    onFlag(side);
  }

  void _publish() {
    final white = liveMillis(Side.white), black = liveMillis(Side.black);
    final active = activeClock;
    if (value.whiteMillis != white ||
        value.blackMillis != black ||
        value.activeClock != active) {
      value = ClockSnapshot(white, black, activeClock: active);
    }
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _watch?.stop();
    super.dispose();
  }
}
