import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import '../../constants.dart';
import 'web_player.dart';

/// Where a browser shows what plays, and what the keys of a keyboard and the buttons of headphones go to.
class BrowserControls implements MediaControls {
  BrowserControls._(this._session, this._player) {
    _player.presses.stream.listen(_requests.add);
  }

  /// Null in a browser that has no such place.
  static BrowserControls? find(WebPlayer player) =>
      web.window.navigator.has('mediaSession') ? BrowserControls._(web.window.navigator.mediaSession, player) : null;

  final web.MediaSession _session;
  final WebPlayer _player;
  final _requests = StreamController<ControlRequest>.broadcast();
  PlayingTitle? _title;
  String? _picture;

  @override
  Stream<ControlRequest> get requests => _requests.stream;

  @override
  bool get showsQueue => false;

  @override
  bool get showsOthers => false;

  @override
  Future<void> show(NowPlaying? playing) async {
    final title = playing?.title;
    if (!identical(title, _title)) {
      _title = title;
      _describe(title);
    }
    _session.playbackState = switch (playing?.status) {
      null => 'none',
      PlayingStatus.paused => 'paused',
      PlayingStatus.playing || PlayingStatus.waiting => 'playing',
    };
    _place(playing);
    _offer('play', playing == null ? null : (_) => const ControlPress(ControlButton.play));
    _offer('pause', playing == null ? null : (_) => const ControlPress(ControlButton.pause));
    _offer('stop', playing == null ? null : (_) => const ControlPress(ControlButton.stop));
    _offer('nexttrack', playing?.hasNext ?? false ? (_) => const ControlPress(ControlButton.next) : null);
    _offer('previoustrack', playing?.hasPrevious ?? false ? (_) => const ControlPress(ControlButton.previous) : null);
    final canSeek = playing?.canSeek ?? false;
    _offer('seekbackward', canSeek ? (asked) => ControlSkip(-(asked.by ?? playing!.skipBack)) : null);
    _offer('seekforward', canSeek ? (asked) => ControlSkip(asked.by ?? playing!.skipForward) : null);
    _offer('seekto', canSeek ? (asked) => ControlSeek(_toDuration(asked.seekTime ?? 0)) : null);
  }

  void _describe(PlayingTitle? title) {
    if (_picture case final String old) {
      web.URL.revokeObjectURL(old);
      _picture = null;
    }
    if (title == null) {
      _session.metadata = null;
      return;
    }

    // It is told by what it begins with, and no address of the server is in it.
    if (title.picture case final picture?) {
      _picture = web.URL.createObjectURL(web.Blob([picture.toJS].toJS));
    }
    _session.metadata = web.MediaMetadata(
      web.MediaMetadataInit(
        title: title.name ?? appName,
        artist: title.detail ?? '',
        album: title.album ?? '',
        artwork: [if (_picture case final String src) web.MediaImage(src: src)].toJS,
      ),
    );
  }

  /// A browser counts on by itself, and takes no place past the end.
  void _place(NowPlaying? playing) {
    final length = playing?.title.length;
    if (playing == null || length == null) {
      return _session.setPositionState();
    }

    final duration = _toSeconds(length);
    _session.setPositionState(
      web.MediaPositionState(
        duration: duration,
        playbackRate: playing.speed,
        position: min(_toSeconds(playing.position), duration),
      ),
    );
  }

  /// Null takes the button away. What a browser does not know it does not take.
  void _offer(String action, ControlRequest Function(_Asked asked)? request) {
    void press(_Asked asked) {
      if (_isFirst()) {
        _requests.add(request!(asked));
      }
    }

    try {
      _session.setActionHandler(action, request == null ? null : press.toJS);
    } on Object {
      return;
    }
  }

  /// Some browsers hand on a key of the keyboard to the page as well. `web/start.js` has seen it then.
  static bool _isFirst() {
    final before = _lastPress;
    final now = web.window.performance.now();
    if (before != null && before.isKey && now - before.at < 500) {
      return false;
    }

    _lastPress = _Press(at: now, isKey: false);
    return true;
  }

  static double _toSeconds(Duration time) => time.inMicroseconds / Duration.microsecondsPerSecond;

  static Duration _toDuration(double seconds) =>
      Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());
}

@JS('everyfinPress')
external _Press? get _lastPress;
@JS('everyfinPress')
external set _lastPress(_Press? press);

extension type _Press._(JSObject _) implements JSObject {
  external factory _Press({double at, bool isKey});
  external double get at;
  external bool get isKey;
}

extension type _Asked._(JSObject _) implements JSObject {
  external double? get seekOffset;
  external double? get seekTime;

  /// How far it wants to go. Null where it leaves that to the app.
  Duration? get by => switch (seekOffset) {
    null || 0 => null,
    final offset => BrowserControls._toDuration(offset),
  };
}
