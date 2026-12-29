import 'dart:typed_data';

import '../../input/gamepad.dart';

/// The capabilities in sysfs, most significant word first. BTN_GAMEPAD is BTN_SOUTH.
bool hasGamepad(String keys) {
  final words = keys.trim().split(RegExp(r'\s+')).reversed;
  int word(int index) => int.tryParse('0x${words.elementAt(index)}') ?? 0;
  return words.length > 4 && hasPadButtons(word(0), word(4));
}

/// BTN_SOUTH, but leave a combined device with KEY_A or BTN_MOUSE alone.
bool hasPadButtons(int keys, int buttons) =>
    buttons & (1 << 48) != 0 && keys & (1 << 30) == 0 && buttons & (1 << 16) == 0;

/// With uinput there is no bound driver. Steam and virtual Xbox 360 controllers emulate these devices.
bool usesXboxButtons(String? driver, int vendor, int product) => switch (driver) {
  'xpad' || 'xpadneo' || 'xone-gip-gamepad' || 'hid-steam' => true,
  null => (vendor, product) == (0x045e, 0x028e) || (vendor, product) == (0x28de, 0x11ff),
  _ => false,
};

typedef AxisInfo = ({int min, int max, int value});

/// Linux input_event on a 64-bit machine. Each SYN_REPORT completes one change, sometimes of several axes.
class Evdev {
  Evdev(this.id, {String? driver, int vendor = 0, int product = 0, required AxisInfo? Function(int) axis})
    : isXbox = usesXboxButtons(driver, vendor, product) {
    void probe(int code) {
      final info = axis(code);
      if (info != null && info.min < info.max) {
        _ranges[code] = info;
        _axes[code] = info.value;
      }
    }

    // hid-steam reserves HAT0 and HAT1 for the two touchpads. Its cross and shoulders are buttons.
    for (final code in const [0, 1, 9, 10, 16, 17, 18, 19, 20, 21]) {
      if (driver == 'hid-steam' && code >= 16 && code <= 19) continue;
      probe(code);
    }

    // With GAS and BRAKE, Z and RZ are the right stick. Otherwise triggers use HAT2 or Z and RZ.
    if (_ranges.containsKey(9) && _ranges.containsKey(10)) {
      _leftTrigger = 10;
      _rightTrigger = 9;
    } else {
      probe(2);
      probe(5);
      _leftTrigger = _ranges.containsKey(21) ? 21 : 2;
      _rightTrigger = _ranges.containsKey(20) ? 20 : 5;
    }
  }

  final int id;
  final bool isXbox;
  final _ranges = <int, AxisInfo>{};
  late final int _leftTrigger, _rightTrigger;

  static const _buttons = {
    0x130: PadButton.south,
    0x131: PadButton.east,
    0x136: PadButton.l1,
    0x137: PadButton.r1,
    0x138: PadButton.l2,
    0x139: PadButton.r2,
    0x13a: PadButton.view,
    0x13b: PadButton.start,
    0x220: PadButton.up,
    0x221: PadButton.down,
    0x222: PadButton.left,
    0x223: PadButton.right,
  };

  /// xpad uses the old aliases BTN_X and BTN_Y for BTN_NORTH and BTN_WEST.
  PadButton? _button(int code) => switch (code) {
    0x133 => isXbox ? PadButton.west : PadButton.north,
    0x134 => isXbox ? PadButton.north : PadButton.west,
    _ => _buttons[code],
  };

  final _down = <PadButton>{};
  final _axes = <int, int>{};

  PadReading? get initial => _axes.isEmpty ? null : _reading(initial: true);
  bool _changed = false;
  bool _dropped = false;

  void add(ByteData bytes, void Function(PadReading) send) {
    for (var offset = 0; offset + 24 <= bytes.lengthInBytes; offset += 24) {
      final type = bytes.getUint16(offset + 16, Endian.host);
      final code = bytes.getUint16(offset + 18, Endian.host);
      final value = bytes.getInt32(offset + 20, Endian.host);
      if (type == 0 && code == 0) {
        if (_changed && !_dropped) {
          send(_reading());
        }
        _changed = _dropped = false;
      } else if (type == 0 && code == 3) {
        // SYN_DROPPED: a release may be missing. Start again after this report.
        _dropped = true;
        _axes.clear();
        _down.clear();
        send(PadReading.gone(id));
      } else if (!_dropped && type == 1 && value != 2) {
        if (_button(code) case final PadButton button) {
          value == 1 ? _down.add(button) : _down.remove(button);
          _changed = true;
        }
      } else if (!_dropped && type == 3 && _ranges.containsKey(code)) {
        _axes[code] = value;
        _changed = true;
      }
    }
  }

  double _axis(int code, {bool stick = false}) {
    final value = _axes[code];
    final range = _ranges[code];
    if (value == null || range == null) {
      return 0;
    }
    final fraction = (value - range.min) / (range.max - range.min);
    return stick ? fraction * 2 - 1 : fraction;
  }

  PadReading _reading({bool initial = false}) {
    final across = _axes[16] ?? 0;
    final down = _axes[17] ?? 0;
    return PadReading(
      id,
      {
        ..._down,
        if (across != 0) across < 0 ? PadButton.left : PadButton.right,
        if (down != 0) down < 0 ? PadButton.up : PadButton.down,
        if (_axis(18) >= 0.5) PadButton.r1,
        if (_axis(19) >= 0.5) PadButton.l1,
      },
      isInitial: initial,
      x: _axis(0, stick: true),
      y: _axis(1, stick: true),
      leftTrigger: _axis(_leftTrigger),
      rightTrigger: _axis(_rightTrigger),
    );
  }
}
