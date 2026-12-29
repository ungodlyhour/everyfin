import 'dart:async';

import 'package:flutter/services.dart';

import '../../input/gamepad.dart';

final _buttons = {
  LogicalKeyboardKey.arrowUp: PadButton.up,
  LogicalKeyboardKey.arrowDown: PadButton.down,
  LogicalKeyboardKey.arrowLeft: PadButton.left,
  LogicalKeyboardKey.arrowRight: PadButton.right,
  LogicalKeyboardKey.gameButtonA: PadButton.south,
  LogicalKeyboardKey.gameButtonB: PadButton.east,
  LogicalKeyboardKey.gameButtonX: PadButton.west,
  LogicalKeyboardKey.gameButtonY: PadButton.north,
  LogicalKeyboardKey.gameButtonLeft1: PadButton.l1,
  LogicalKeyboardKey.gameButtonRight1: PadButton.r1,
  LogicalKeyboardKey.gameButtonLeft2: PadButton.l2,
  LogicalKeyboardKey.gameButtonRight2: PadButton.r2,
  LogicalKeyboardKey.gameButtonStart: PadButton.start,
  LogicalKeyboardKey.gameButtonSelect: PadButton.view,
};

class _AndroidPad {
  final buttons = <PadButton>{};
  var axes = (x: 0.0, y: 0.0, hatX: 0.0, hatY: 0.0, left: 0.0, right: 0.0);

  PadReading report(int id, {bool initial = false}) => PadReading(
    id,
    {
      ...buttons,
      if (axes.hatX != 0) axes.hatX < 0 ? PadButton.left : PadButton.right,
      if (axes.hatY != 0) axes.hatY < 0 ? PadButton.up : PadButton.down,
    },
    isInitial: initial,
    x: axes.x,
    y: axes.y,
    leftTrigger: axes.left,
    rightTrigger: axes.right,
  );
}

Stream<PadReading> androidGamepads() {
  final pads = <int, _AndroidPad>{};
  // Android reports changes. Seed the shared release thresholds with the last known axes, so a
  // genuinely new direction or trigger in the first report after focus returns still counts.
  late final StreamController<PadReading> reports;
  reports = StreamController<PadReading>.broadcast(
    onListen: () => pads.forEach((id, pad) => reports.add(pad.report(id, initial: true))),
    onCancel: () {
      for (final pad in pads.values) {
        pad.buttons.clear();
      }
    },
  );
  const MethodChannel('client/gamepads').setMethodCallHandler((call) async {
    switch ((call.method, call.arguments)) {
      case ('cancel', int id):
        if (pads.remove(id) != null) reports.add(PadReading.gone(id));
      case ('motion', [int id, ...final samples]):
        final pad = pads[id] ??= _AndroidPad();
        for (var i = 0; i + 6 <= samples.length; i += 6) {
          final axes = (
            x: samples[i] as double,
            y: samples[i + 1] as double,
            hatX: samples[i + 2] as double,
            hatY: samples[i + 3] as double,
            left: samples[i + 4] as double,
            right: samples[i + 5] as double,
          );
          if (pad.axes != axes) {
            pad.axes = axes;
            if (reports.hasListener) reports.add(pad.report(id));
          }
        }
      case ('down' || 'up', [int id, int code]) when reports.hasListener:
        final button = _buttons[kAndroidToLogicalKey[code]];
        if (button == null) return;
        final pad = pads[id] ??= _AndroidPad();
        if (call.method == 'down' ? pad.buttons.add(button) : pad.buttons.remove(button)) {
          reports.add(pad.report(id));
        }
    }
  });
  return reports.stream;
}
