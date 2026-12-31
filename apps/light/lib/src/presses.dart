import 'package:core/core.dart';

import 'look.dart';

/// Whether somebody is about to press a key or has only just done so. Then nothing changes under their hand.
class Presses {
  Presses(this._clock);

  final AppClock _clock;
  final _held = <int>{};
  Duration? _last;

  bool get isOn => _held.isNotEmpty || _last != null && _clock.steady - _last! < delay('reactionTime');

  void down(int code) {
    _held.add(code);
    _last = _clock.steady;
  }

  void up(int code) {
    _held.remove(code);
    _last = _clock.steady;
  }

  /// Nobody hears of a key that is let go while the app is out of sight.
  void forget() => _held.clear();
}
