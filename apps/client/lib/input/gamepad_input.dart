import 'dart:async';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../scope.dart';
import 'gamepad.dart';

/// A private usage page, so a real key of the same name can still be down.
const _page = 0xff00;
bool fromGamepad(KeyEvent event) => event.physicalKey.usbHidUsage >> 16 == _page;

class GamepadInput with WidgetsBindingObserver {
  GamepadInput(this._services, this._use) {
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  final Services _services;
  final PadUse Function() _use;
  late final _pads = Gamepads(now: () => _services.clock.steady, send: _send);
  StreamSubscription<PadReading>? _readings;
  Timer? _repeat;
  bool _hasFocus = true;

  bool get _inFront => _hasFocus && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _listen();

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    _hasFocus = event.state == ViewFocusState.focused;
    _listen();
  }

  void _listen() {
    if (!_inFront) {
      return _stop();
    }
    if (_services.platform case final WithGamepads source) {
      _readings ??= source.gamepads.listen(_read);
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
  }

  void _stop() {
    unawaited(_readings?.cancel());
    _readings = null;
    _repeat?.cancel();
    _pads.clear();
  }

  /// The press itself may have opened the page. Finish dispatching it before sending the cancellations.
  void pageChanged() {
    if (_readings != null && _pads.isHolding) {
      _repeat?.cancel();
      scheduleMicrotask(_pads.interrupt);
    }
  }

  void _read(PadReading reading) {
    _pads.read(reading, _use());
    // Reports of a moving stick must not keep putting off the next repeat.
    if (!(_repeat?.isActive ?? false) || _pads.nextRepeat == null) {
      _schedule();
    }
  }

  void _schedule() {
    _repeat?.cancel();
    if (_pads.nextRepeat case final Duration after) {
      _repeat = Timer(after, () {
        _pads.repeat();
        _schedule();
      });
    }
  }

  /// Goes through the same early handlers, focused areas and shortcuts as a key from the system.
  void _send(PadAction action, PadChange change) {
    final logical = switch (action) {
      PadAction.up => LogicalKeyboardKey.arrowUp,
      PadAction.down => LogicalKeyboardKey.arrowDown,
      PadAction.left => LogicalKeyboardKey.arrowLeft,
      PadAction.right => LogicalKeyboardKey.arrowRight,
      PadAction.select => LogicalKeyboardKey.select,
      PadAction.back => LogicalKeyboardKey.goBack,
      PadAction.playPause => LogicalKeyboardKey.mediaPlayPause,
      PadAction.search => LogicalKeyboardKey.browserSearch,
      PadAction.rewind => LogicalKeyboardKey.mediaRewind,
      PadAction.forward => LogicalKeyboardKey.mediaFastForward,
      PadAction.previous => LogicalKeyboardKey.mediaTrackPrevious,
      PadAction.next => LogicalKeyboardKey.mediaTrackNext,
      PadAction.channelUp => LogicalKeyboardKey.channelUp,
      PadAction.channelDown => LogicalKeyboardKey.channelDown,
      PadAction.menu => LogicalKeyboardKey.contextMenu,
      PadAction.tab => LogicalKeyboardKey.tab,
    };
    final physical = PhysicalKeyboardKey((_page << 16) + action.index);
    final time = _services.clock.steady;
    final event = switch (change) {
      PadChange.down => KeyDownEvent(physicalKey: physical, logicalKey: logical, timeStamp: time),
      PadChange.repeat => KeyRepeatEvent(physicalKey: physical, logicalKey: logical, timeStamp: time),
      _ => KeyUpEvent(
        physicalKey: physical,
        logicalKey: logical,
        timeStamp: time,
        synthesized: change == PadChange.cancel,
      ),
    };
    HardwareKeyboard.instance.handleKeyEvent(event);
    // ignore: deprecated_member_use
    ServicesBinding.instance.keyEventManager.keyMessageHandler?.call(KeyMessage([event], null));
  }
}
