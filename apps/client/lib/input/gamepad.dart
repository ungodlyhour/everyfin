/// A device that reports controllers separately from the keyboard.
abstract interface class WithGamepads {
  Stream<PadReading> get gamepads;

  /// Whether a controller needs the app's keys beside a text field. Phones and tablets show their own.
  bool get needsGamepadKeyboard;
}

enum PadButton { up, down, left, right, south, east, west, north, l1, r1, l2, r2, start, view }

/// One whole report. Right and down are positive, from -1 to 1. Triggers go from 0 to 1.
class PadReading {
  const PadReading(
    this.id,
    this.buttons, {
    this.isInitial = false,
    this.x = 0,
    this.y = 0,
    this.leftTrigger = 0,
    this.rightTrigger = 0,
  }) : isGone = false;

  const PadReading.gone(this.id)
    : isGone = true,
      isInitial = false,
      buttons = const {},
      x = 0,
      y = 0,
      leftTrigger = 0,
      rightTrigger = 0;

  final int id;
  final Set<PadButton> buttons;
  final double x, y, leftTrigger, rightTrigger;
  final bool isGone;

  /// A snapshot of what was already down when listening began.
  final bool isInitial;
}

enum PadUse { browsing, sound, video, channel }

enum PadAction {
  up,
  down,
  left,
  right,
  select,
  back,
  playPause,
  search,
  rewind,
  forward,
  previous,
  next,
  channelUp,
  channelDown,
  menu,
  tab;

  bool get repeats => switch (this) {
    up || down || left || right || rewind || forward || channelUp || channelDown => true,
    _ => false,
  };
}

enum PadChange { down, repeat, up, cancel }

PadAction _action(PadButton button, PadUse use) => switch (button) {
  PadButton.up => PadAction.up,
  PadButton.down => PadAction.down,
  PadButton.left => PadAction.left,
  PadButton.right => PadAction.right,
  PadButton.south => PadAction.select,
  PadButton.east => PadAction.back,
  PadButton.west => PadAction.playPause,
  PadButton.north => PadAction.search,
  PadButton.l1 => switch (use) {
    PadUse.channel => PadAction.channelDown,
    PadUse.browsing => PadAction.channelUp,
    _ => PadAction.rewind,
  },
  PadButton.r1 => switch (use) {
    PadUse.channel => PadAction.channelUp,
    PadUse.browsing => PadAction.channelDown,
    _ => PadAction.forward,
  },
  PadButton.l2 => PadAction.previous,
  PadButton.r2 => PadAction.next,
  PadButton.start when use == PadUse.browsing || use == PadUse.sound => PadAction.menu,
  PadButton.start || PadButton.view => PadAction.tab,
};

class _Pad {
  PadButton? stick;
  bool waitForCentre = false;

  /// Null means it belonged to the previous page or window.
  final held = <PadButton, PadAction?>{};

  void interrupt() {
    waitForCentre |= stick != null;
    held.updateAll((_, _) => null);
  }

  void read(PadReading reading, PadUse use) {
    final PadReading(:x, :y, :leftTrigger, :rightTrigger) = reading;
    final horizontal = x < 0 ? PadButton.left : PadButton.right;
    final vertical = y < 0 ? PadButton.up : PadButton.down;
    final wanted = x.abs() > y.abs() || x.abs() == y.abs() && stick == horizontal ? horizontal : vertical;
    final threshold = reading.isInitial || wanted == stick ? 0.35 : 0.55;
    stick = (wanted == horizontal ? x : y).abs() >= threshold ? wanted : null;
    if (waitForCentre) {
      waitForCentre = x.abs() >= 0.35 || y.abs() >= 0.35;
      stick = null;
    }
    double triggerThreshold(PadButton button) => reading.isInitial || held.containsKey(button) ? 0.25 : 0.5;
    final down = {
      ...reading.buttons,
      ?stick,
      if (leftTrigger >= triggerThreshold(PadButton.l2)) PadButton.l2,
      if (rightTrigger >= triggerThreshold(PadButton.r2)) PadButton.r2,
    };
    held.removeWhere((button, _) => !down.contains(button));
    for (final button in down) {
      // A film may end before the shoulder is let go.
      held.putIfAbsent(button, () => _action(button, use));
    }
    if (reading.isInitial) {
      interrupt();
    }
  }
}

/// All the controllers in the room share one remote. A key stays down until the last one lets go.
class Gamepads {
  Gamepads({required this.now, required this.send});

  static const _pause = Duration(milliseconds: 400);
  static const _interval = Duration(milliseconds: 50);

  final Duration Function() now;
  final void Function(PadAction action, PadChange change) send;
  final _pads = <int, _Pad>{};
  final _held = <PadAction, Duration?>{};

  void read(PadReading reading, PadUse use) {
    if (reading.isGone) {
      _pads.remove(reading.id);
    } else {
      (_pads[reading.id] ??= _Pad()).read(reading, use);
    }

    final down = {for (final pad in _pads.values) ...pad.held.values.nonNulls};
    for (final key in _held.keys.toSet().difference(down)) {
      _held.remove(key);
      send(key, reading.isGone || reading.isInitial ? PadChange.cancel : PadChange.up);
    }
    for (final key in down) {
      if (!_held.containsKey(key)) {
        _held[key] = key.repeats ? now() + _pause : null;
        send(key, PadChange.down);
      }
    }
  }

  bool get isHolding => _held.isNotEmpty;

  Duration? get nextRepeat {
    Duration? next;
    for (final at in _held.values.nonNulls) {
      if (next == null || at < next) {
        next = at;
      }
    }
    return next == null ? null : next - now();
  }

  void repeat() {
    final time = now();
    for (final key in _held.keys) {
      final at = _held[key];
      if (at != null && time >= at) {
        _held[key] = time + _interval;
        send(key, PadChange.repeat);
      }
    }
  }

  void interrupt() {
    for (final pad in _pads.values) {
      pad.interrupt();
    }
    _cancel();
  }

  void clear() {
    _pads.clear();
    _cancel();
  }

  void _cancel() {
    for (final key in _held.keys) {
      send(key, PadChange.cancel);
    }
    _held.clear();
  }
}
