import '../ports.dart';

/// What time it was on a server, and on the device just then.
class _Mark {
  const _Mark({
    required this.time,
    required this.uptime,
    required this.wall,
    required this.shift,
    required this.start,
    required this.isSure,
  });

  /// Null for anything that is none.
  static _Mark? read(Object? json) => switch (json) {
    {
      'time': final int time,
      'uptime': final int uptime,
      'wall': final int wall,
      'shift': final int shift,
      'isSure': final bool isSure,
    } =>
      _Mark(
        time: _readTime(time),
        uptime: Duration(milliseconds: uptime),
        wall: _readTime(wall),
        shift: Duration(milliseconds: shift),
        start: switch (json['start']) {
          final String start => start,
          _ => null,
        },
        isSure: isSure,
      ),
    _ => null,
  };

  static DateTime _readTime(int time) => DateTime.fromMillisecondsSinceEpoch(time, isUtc: true);

  final DateTime time;
  final Duration uptime;

  /// What the clock of the device said.
  final DateTime wall;

  /// How far the server was ahead of that when it was last known.
  final Duration shift;

  /// See [DeviceClock.start].
  final String? start;

  /// Whether that is the time, and not only the earliest that it can be.
  final bool isSure;

  Map<String, Object?> get json => {
    'time': time.millisecondsSinceEpoch,
    'uptime': uptime.inMilliseconds,
    'wall': wall.millisecondsSinceEpoch,
    'shift': shift.inMilliseconds,
    'start': ?start,
    'isSure': isSure,
  };
}

/// What time it is on a server that is out of reach, on a device whose clock somebody may set.
///
/// For as long as the device is on, it goes by how long that has been, which nobody can change. After a start nothing says how
/// long the device was off but its clock, so that is believed then, as long as it does not say that time has gone back.
class AwayClock {
  AwayClock(this._device, {Object? kept}) : _mark = _Mark.read(kept);

  final DeviceClock _device;
  _Mark? _mark;

  /// Null until the server has said anything.
  Object? get json => _mark?.json;

  bool get isKnown => _mark != null;

  void learn(DateTime time) => _mark = _markAt(time.toUtc());

  /// Without anything from the server it is what the device says.
  DateTime now() => _read().time;

  /// Remembers what time it is by now, so that it cannot go back behind that.
  void keep() => _mark = _mark == null ? null : _read();

  _Mark _read() {
    final mark = _mark;
    if (mark == null) {
      return _markAt(_device.now().toUtc());
    }

    final isOn = _isSameStart(mark);
    final least = mark.time.add(isOn ? _device.uptime - mark.uptime : _device.uptime);
    if (isOn && mark.isSure) {
      return _markAt(least);
    }

    // Somebody may have set the clock right meanwhile, or it is as wrong as before. Whichever makes it earlier.
    final wall = _device.now().toUtc();
    final said = [wall, wall.add(mark.shift)]..sort();
    final soonest = said.where((time) => !time.isBefore(least)).firstOrNull;
    // One that has lost the time may still find it.
    return soonest == null ? _markAt(least, lostShift: mark.shift) : _markAt(soonest);
  }

  _Mark _markAt(DateTime time, {Duration? lostShift}) {
    final wall = _device.now().toUtc();
    return _Mark(
      time: time,
      uptime: _device.uptime,
      wall: wall,
      shift: lostShift ?? time.difference(wall),
      start: _device.start,
      isSure: lostShift == null,
    );
  }

  /// Whether the device has been on since then.
  bool _isSameStart(_Mark mark) {
    if (_device.uptime < mark.uptime) {
      return false;
    }

    if ((_device.start, mark.start) case (final String now, final String then)) {
      return now == then;
    }

    // A device that was started since then was so later than it had been on by then. A clock that has moved by less was set.
    final moved = _device.now().toUtc().difference(mark.wall) - (_device.uptime - mark.uptime);
    return moved < mark.uptime;
  }
}
