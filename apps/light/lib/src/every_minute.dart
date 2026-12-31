import 'dart:async';

import 'package:core/core.dart';

/// Does something at the start of every minute, and when it turns out to be another time: EveryMinute in the client.
class EveryMinute {
  EveryMinute(this._clock, this._work) {
    _stopLeaps = _clock.leaps.listen((_) => run());
    _wait();
  }

  final AppClock _clock;
  final void Function() _work;
  late final void Function() _stopLeaps;
  late Timer _next;

  void run() {
    _next.cancel();
    _wait();
    _work();
  }

  void stop() {
    _stopLeaps();
    _next.cancel();
  }

  void _wait() => _next = Timer(Duration(seconds: 60 - _clock.now().second), run);
}
