import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../shared/video_hole.dart';
import 'piece_stream.dart';
import 'web_session.dart';

/// The player that a browser has. It lies behind the app, which leaves a hole for it.
class WebPlayer implements VideoPlayer {
  WebPlayer(this._relay) {
    _shape.addListener(_fit);
    _fit();
    _moveTo(null);
    PieceStream.fetchSoon();
    for (final press in ['pointerup', 'touchend', 'keydown']) {
      web.window.addEventListener(
        press,
        ((web.Event _) => _unlock()).toJS,
        web.AddEventListenerOptions(capture: true, once: true, passive: true),
      );
    }
  }

  final PlaylistRelay _relay;

  /// The first is for what plays, and the other for what comes after it.
  final _videos = [_make(), _make()];
  final _picture = ValueNotifier<Size?>(null);
  final _shape = ValueNotifier(PictureShape.fit);
  WebSession? _session;

  /// The song that follows, once somebody has named it.
  WebSession? _next;

  web.HTMLVideoElement get _video => _videos.first;

  /// It says no word about the colours in a video of another address, unless that is asked for as everything else is.
  static web.HTMLVideoElement _make() => web.HTMLVideoElement()
    ..crossOrigin = 'anonymous'
    ..playsInline = true
    ..disableRemotePlayback = true
    ..preload = 'auto'
    ..style.position = 'fixed';

  /// Buttons that a browser has for a video itself, such as those in its small window.
  final presses = StreamController<ControlRequest>.broadcast();

  /// What plays now.
  web.HTMLVideoElement get video => _video;

  /// Hears an [event] of what plays now.
  void listen(String event, void Function() onEvent) {
    for (final video in _videos) {
      video.addEventListener(event, ((web.Event _) => video == _video ? onEvent() : null).toJS);
    }
  }

  /// Safari only lets those play with sound that did something while somebody pressed, and a film takes a moment to begin.
  void _unlock() {
    for (final video in _videos) {
      if (video.networkState == web.HTMLMediaElement.NETWORK_EMPTY) {
        video.load();
      }
    }
  }

  Widget buildVideo(BuildContext context) => VideoHole(picture: _picture, shape: _shape, onFrame: _moveTo);

  void _moveTo(Rect? frame) {
    final part = partOfWindow(frame);
    String write(double? length, String all) => length == null ? all : '${length}px';
    for (final video in _videos) {
      video.style
        ..left = write(part?.left, '0')
        ..top = write(part?.top, '0')
        ..width = write(part?.width, '100%')
        ..height = write(part?.height, '100%');
    }
  }

  void _fit() {
    for (final video in _videos) {
      video.style.objectFit = switch (_shape.value) {
        PictureShape.fit => 'contain',
        PictureShape.zoom => 'cover',
        PictureShape.stretch => 'fill',
      };
    }
  }

  void _measure() => _picture.value = _session == null || _video.videoWidth == 0
      ? null
      : Size(_video.videoWidth.toDouble(), _video.videoHeight.toDouble());

  @override
  Future<PlayerSession> open(
    Uri uri, {
    bool isGrowing = false,
    ExpectedPicture? picture,
    bool hasSound = false,
    bool isSoundAlone = false,
  }) async {
    final next = _next;
    final isExpected = next != null && next.uri == uri && !next.isDone && !next.isOver;
    if (!isExpected) {
      expect(null);
    }
    _next = null;
    await _session?.close();
    _video.remove();
    final session = isExpected
        ? next
        : (_begin(_video, (uri: uri, isGrowing: isGrowing, hasPicture: picture != null, hasSound: hasSound))..begin());
    if (session.video != _video) {
      _videos.add(_videos.removeAt(0));
    }
    web.document.body!.prepend(_video);
    return _session = session;
  }

  WebSession _begin(web.HTMLVideoElement video, Wanted wanted) {
    late final WebSession session;
    return session = WebSession(
      video,
      wanted,
      relay: _relay,
      onSize: _measure,
      onPlayed: () => presses.add(const ControlPress(ControlButton.play)),
      onEnding: ({required isDue}) {
        if (session == _session) {
          isDue ? _next?.play().ignore() : _next?.rewind();
        }
      },
      onClosed: () {
        if (_session == session) {
          _session = null;
          _measure();
        }
      },
    );
  }

  @override
  void setPictureShape(PictureShape shape) => _shape.value = shape;

  @override
  void rest() {
    expect(null);
    _video.remove();
  }

  /// It waits in the other element until this one ends.
  @override
  void expect(NextSong? next) {
    if (_next case final WebSession known when known.uri != next?.uri || known.isDone) {
      _next = null;
      unawaited(known.close());
    }
    if (next case (:final uri, :final volume)) {
      _next ??= _begin(_videos.last, (uri: uri, isGrowing: false, hasPicture: false, hasSound: false))
        ..prepare().ignore();
      _next!.setVolume(volume).ignore();
    }
  }
}
