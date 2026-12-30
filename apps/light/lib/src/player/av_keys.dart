import 'dart:async';

import 'package:core/core.dart';

/// The same press sometimes arrives through both a key event and the browser's media controls.
class AvKeys {
  AvKeys({Duration Function()? now}) : _now = now ?? _clock;

  static final _watch = Stopwatch()..start();
  static Duration _clock() => _watch.elapsed;

  static const _echo = Duration(milliseconds: 500);
  static const _buttons = {
    'MediaPlayPause': ControlButton.playPause,
    'MediaPlay': ControlButton.play,
    'MediaPause': ControlButton.pause,
    'MediaStop': ControlButton.stop,
    'MediaTrackNext': ControlButton.next,
    'MediaTrackPrevious': ControlButton.previous,
  };
  static final names = {
    ..._buttons.keys,
    'ChannelUp',
    'ChannelDown',
    'MediaRewind',
    'MediaFastForward',
    'Minus',
    for (int i = 0; i <= 9; i++) '$i',
  };

  final Duration Function() _now;
  final _presses = StreamController<ControlRequest>.broadcast();
  final _channels = StreamController<int>.broadcast();
  Stream<int> get channels => _channels.stream;
  final _digits = StreamController<String>.broadcast();
  Stream<ControlRequest> get presses => _presses.stream;
  Stream<String> get digits => _digits.stream;
  Duration skipBack = defaultSkipBack;
  Duration skipForward = defaultSkipForward;
  final _recent = <({String name, bool media, Duration time})>[];

  bool press(String name, {bool media = false, bool repeat = false}) {
    if (!names.contains(name)) return false;
    if (name == 'ChannelUp' || name == 'ChannelDown') {
      _channels.add(name == 'ChannelUp' ? 1 : -1);
      return true;
    }
    if (repeat) return true;
    final now = _now();
    _recent.removeWhere((key) => now - key.time >= _echo);
    final echo = _recent.indexWhere((key) => key.media != media && _same(key.name, name));
    if (echo >= 0) {
      _recent.removeAt(echo);
      return true;
    }
    _recent.add((name: name, media: media, time: now));
    if (_buttons[name] case final button?) {
      _presses.add(ControlPress(button));
    } else if (name == 'MediaRewind' || name == 'MediaFastForward') {
      _presses.add(ControlSkip(name == 'MediaRewind' ? -skipBack : skipForward));
    } else {
      _digits.add(name == 'Minus' ? '-' : name);
    }
    return true;
  }

  static bool _same(String first, String second) {
    const toggles = {'MediaPlayPause', 'MediaPlay', 'MediaPause'};
    return first == second ||
        (toggles.contains(first) && toggles.contains(second) && {first, second}.contains('MediaPlayPause'));
  }
}
