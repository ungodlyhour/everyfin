import '../ports.dart';

/// Server time advanced only by the clock that runs. After a restart we know how long the device has been
/// on again, but not how long it was off.
class AwayClock {
  AwayClock(this._device, {Object? kept}) {
    if (kept case {'time': final int time, 'uptime': final int uptime, 'start': final String? start}
        when time >= 0 &&
            time <= DateTime.utc(9999).microsecondsSinceEpoch &&
            uptime >= 0 &&
            uptime <= const Duration(days: 36525).inMicroseconds) {
      final since = _device.uptime;
      final restarted =
          since.inMicroseconds < uptime || start != null && _device.start != null && _device.start != start;
      _zero = DateTime.fromMicrosecondsSinceEpoch(time - (restarted ? 0 : uptime), isUtc: true);
    }
  }

  final DeviceClock _device;
  DateTime? _zero;

  bool get isKnown => _zero != null;

  void learn(DateTime time) => _zero = time.toUtc().subtract(_device.uptime);

  DateTime now() => _zero?.add(_device.uptime) ?? _device.now().toUtc();

  Object? get json {
    final uptime = _device.uptime;
    return _zero == null
        ? null
        : {'time': _zero!.add(uptime).microsecondsSinceEpoch, 'uptime': uptime.inMicroseconds, 'start': _device.start};
  }
}
