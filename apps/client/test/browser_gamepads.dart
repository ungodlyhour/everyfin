import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:client/input/gamepad.dart';
import 'package:client/platform/web/browser_gamepads.dart';

/// A browser that replaces a controller between frames. See tool/check.sh test-browser-gamepads.
Future<void> main() async {
  final listeners = <String, JSFunction>{};
  JSFunction? frame;
  JSAny? pad;
  globalContext['window'] = {
    'navigator': {
      'getGamepads': (() => [pad].jsify()).toJS,
    },
    'requestAnimationFrame': ((JSFunction callback) {
      frame = callback;
      return 1;
    }).toJS,
    'cancelAnimationFrame': ((int id) {
      frame = null;
    }).toJS,
    'addEventListener': ((String name, JSFunction callback) {
      listeners[name] = callback;
    }).toJS,
    'removeEventListener': ((String name, JSFunction callback) {
      if (listeners[name] == callback) listeners.remove(name);
    }).toJS,
  }.jsify();

  void connect(bool held) {
    pad = {
      'connected': true,
      'mapping': 'standard',
      'index': 0,
      'timestamp': 1,
      'axes': [0, 0],
      'buttons': List.generate(16, (i) => {'pressed': i == 0 && held, 'value': 0}),
    }.jsify();
    listeners['gamepadconnected']!.callAsFunction(null, {'gamepad': pad}.jsify());
  }

  final reports = <PadReading>[];
  final subscription = browserGamepads().listen(reports.add);
  connect(true);
  listeners['gamepaddisconnected']?.callAsFunction(null, {'gamepad': pad}.jsify());
  if (frame != null) throw StateError('Still polling after the last pad left');
  connect(false);
  frame!.callAsFunction(null, 1.toJS);
  // Give the stream a turn for each report.
  for (var i = 0; i < 3; i++) {
    await Future<void>.microtask(() {});
  }
  await subscription.cancel();
  if (reports.length != 3 ||
      !reports.first.buttons.contains(PadButton.south) ||
      !reports[1].isGone ||
      reports.last.isGone ||
      reports.last.buttons.isNotEmpty) {
    throw StateError('Reusing a slot must cancel OK and read the new pad even at the same timestamp');
  }
  if (reports.first.isInitial) throw StateError('The first press on a new pad was ignored');
  if (!(await browserGamepads().first).isInitial) throw StateError('On return, a snapshot counted as a press');
  if (frame != null || listeners.isNotEmpty) throw StateError('Still watching after cancellation');
}
