import 'package:core/core.dart';

/// The clocks of a device that somebody may set, switch off and start again.
class FakeDevice implements DeviceClock {
  FakeDevice(this.time, {this.uptime = Duration.zero});

  DateTime time;
  String? timeZone;
  int _starts = 1;

  @override
  Duration uptime;

  /// Null on a device that does not say it.
  @override
  String? get start => saysStart ? 'start $_starts' : null;
  bool saysStart = true;

  @override
  bool hasTimeZone = true;

  @override
  bool canSetTimeZone = true;

  @override
  DateTime now() => time;

  @override
  void setTimeZone(String? rule) => timeZone = rule;

  void pass(Duration duration) {
    uptime += duration;
    time = time.add(duration);
  }

  /// It was [off] for a while, and has been on [since].
  void restart({Duration off = const Duration(minutes: 1), Duration since = const Duration(minutes: 1)}) {
    _starts++;
    time = time.add(off + since);
    uptime = since;
  }
}
