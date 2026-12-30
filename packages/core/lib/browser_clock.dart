import 'src/constants.dart';
import 'src/ports.dart';

class BrowserClock implements DeviceClock {
  BrowserClock({DateTime Function() now = DateTime.now, Stopwatch? watch})
    : _now = now,
      _watch = (watch ?? Stopwatch())..start();

  final DateTime Function() _now;

  /// Some browsers let it rest while the computer sleeps.
  final Stopwatch _watch;
  late final _start = _now();

  /// How far the time of day was ahead of the watch. It leaps when the computer wakes up, or when someone sets it.
  Duration _lead = Duration.zero;
  Duration _slept = Duration.zero;

  @override
  DateTime now() => _now();

  @override
  Duration get uptime {
    final lead = _now().difference(_start) - _watch.elapsed;
    final missed = lead - _lead;
    _lead = lead;
    if (missed >= clockTolerance) {
      _slept += missed;
    }
    return _watch.elapsed + _slept;
  }

  @override
  String? get start => null;

  @override
  bool get hasTimeZone => true;

  @override
  bool get canSetTimeZone => false;

  @override
  void setTimeZone(String? rule) {}
}
