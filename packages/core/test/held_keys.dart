import 'package:core/core.dart';

import 'fakes.dart';

/// How a remote or a keyboard says that a key is held: after how many milliseconds it repeats it for the first time, and
/// the times between those that follow, over and over.
typedef KeyRepeats = ({String of, int first, List<int> gaps});

/// Where they are from:
/// - Android: 400 ms (500 until Android 10) and then every 50, `ViewConfiguration` in AOSP. Our host lets every other one
///   through, so 100. Seen on emulators with Android 9 and 16. Fire TV and the Philips are Android.
/// - Apple TV: 400 ms and then every 80, `TvRemoteConfig` of flutter-tvos 3.50.4-tvos.1.14.0.
/// - Samsung: the TV repeats the key itself (`tizen_window_ecore_wl2.cc` of the embedder), and nobody has written down how
///   often. All that went by it was made for 100 ms.
/// - LG: neither written down nor measured. The slow one here is a guess, with gaps as uneven as those of a weak remote.
/// - Windows: 250 to 1000 ms and then every 33 to 400, `SPI_SETKEYBOARDDELAY` and `SPI_SETKEYBOARDSPEED`. X.org: 660 and
///   40, `XkbSetAutoRepeatRate`. Sway: 600 and 40, `sway-input(5)`.
/// - Mac: up to 1800 ms, as people report who set it by hand (120 steps of 15 ms). Not tried.
const keyRepeats = <KeyRepeats>[
  (of: 'Android', first: 400, gaps: [100]),
  (of: 'Android 9', first: 500, gaps: [100]),
  (of: 'an Apple TV', first: 400, gaps: [80]),
  (of: 'a Samsung TV', first: 400, gaps: [100]),
  (of: 'a slow and uneven remote', first: 500, gaps: [90, 210, 130, 380, 60]),
  (of: 'a keyboard at its fastest', first: 250, gaps: [33]),
  (of: 'a keyboard at its slowest', first: 1000, gaps: [400]),
  (of: 'X.org', first: 660, gaps: [40]),
  (of: 'Sway', first: 600, gaps: [40]),
  (of: 'a Mac that waits the longest', first: 1800, gaps: [90]),
];

/// A key that is held as one of those does it.
class HeldKey {
  HeldKey(this._mark, this._timers, {this.repeats = usual, this.skip, this.rest});

  static const usual = (of: 'a TV', first: 400, gaps: [100]);

  final LineMark _mark;
  final HeldTimers _timers;
  final KeyRepeats repeats;

  /// See [LineMark.press].
  final Duration? skip;
  final Duration? rest;

  /// Has the key down for as long as that. Without [isLetGo] the word that it was let go is lost.
  void hold(int direction, Duration duration, {bool isLetGo = true}) {
    _mark.press(direction, skip: skip, rest: rest);
    var passed = 0;
    var next = repeats.first;
    for (var count = 0; next <= duration.inMilliseconds; count++) {
      _timers.pass(Duration(milliseconds: next - passed));
      _mark.repeat(direction);
      passed = next;
      next += repeats.gaps[count % repeats.gaps.length];
    }
    _timers.pass(duration - Duration(milliseconds: passed));
    if (isLetGo) {
      _mark.release(direction);
    }
  }

  /// A short press.
  void press(int direction) => hold(direction, const Duration(milliseconds: 90));
}
