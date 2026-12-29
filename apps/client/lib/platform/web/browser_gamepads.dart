import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import '../../input/gamepad.dart';

/// Only the standard layout says where the buttons are.
const _buttons = {
  0: PadButton.south,
  1: PadButton.east,
  2: PadButton.west,
  3: PadButton.north,
  4: PadButton.l1,
  5: PadButton.r1,
  8: PadButton.view,
  9: PadButton.start,
  12: PadButton.up,
  13: PadButton.down,
  14: PadButton.left,
  15: PadButton.right,
};

Stream<PadReading> browserGamepads() => Stream.multi((listener) {
  final window = web.window;
  var last = <int, double>{};
  int? frame;
  var initial = true;

  void read(double _) {
    frame = null;
    final found = <int, double>{};
    try {
      for (final pad in window.navigator.getGamepads().toDart.nonNulls) {
        if (!pad.connected || pad.mapping != 'standard') {
          continue;
        }
        found[pad.index] = pad.timestamp;
        if (pad.timestamp != 0 && last[pad.index] == pad.timestamp) {
          continue;
        }
        final buttons = pad.buttons.toDart;
        final axes = pad.axes.toDart;
        listener.add(
          PadReading(
            pad.index,
            {
              for (final entry in _buttons.entries)
                if (buttons[entry.key].pressed) entry.value,
            },
            isInitial: initial,
            leftTrigger: buttons[6].value,
            rightTrigger: buttons[7].value,
            x: axes[0].toDartDouble,
            y: axes[1].toDartDouble,
          ),
        );
      }
    } on Object {
      // Older browsers, insecure pages and pages whose permissions forbid controllers.
      found.clear();
    }
    for (final id in last.keys) {
      if (!found.containsKey(id)) {
        listener.add(PadReading.gone(id));
      }
    }
    last = found;
    if (found.isNotEmpty) {
      frame = window.requestAnimationFrame(read.toJS);
    }
  }

  final connected = ((web.Event _) {
    if (frame == null) {
      read(0);
    }
  }).toJS;
  final disconnected = ((web.GamepadEvent event) {
    final id = event.gamepad.index;
    if (last.remove(id) != null) {
      listener.add(PadReading.gone(id));
    }
    if (last.isEmpty && frame != null) {
      window.cancelAnimationFrame(frame!);
      frame = null;
    }
  }).toJS;
  window.addEventListener('gamepadconnected', connected);
  window.addEventListener('gamepaddisconnected', disconnected);
  read(0);
  initial = false;
  listener.onCancel = () {
    window.removeEventListener('gamepadconnected', connected);
    window.removeEventListener('gamepaddisconnected', disconnected);
    if (frame != null) {
      window.cancelAnimationFrame(frame!);
    }
  };
});
