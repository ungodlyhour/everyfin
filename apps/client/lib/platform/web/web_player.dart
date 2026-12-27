import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../shared/video_hole.dart';

/// The player that a browser has for a whole file, and some also for one in pieces. It lies behind the app, which leaves a hole
/// for it.
class WebPlayer implements VideoPlayer {
  WebPlayer(this._logger) {
    _video
      ..playsInline = true
      ..disableRemotePlayback = true
      ..style.position = 'fixed'
      ..addEventListener('resize', ((web.Event _) => _measure()).toJS);
    _shape.addListener(_fit);
    _fit();
    _moveTo(null);
  }

  final Logger _logger;
  final _video = web.document.createElement('video') as web.HTMLVideoElement;
  final _picture = ValueNotifier<Size?>(null);
  final _shape = ValueNotifier(PictureShape.fit);
  _WebSession? _session;

  Widget buildVideo(BuildContext context) => VideoHole(picture: _picture, shape: _shape, onFrame: _moveTo);

  void _moveTo(Rect? frame) {
    final part = partOfWindow(frame);
    String write(double? length, String all) => length == null ? all : '${length}px';
    _video.style
      ..left = write(part?.left, '0')
      ..top = write(part?.top, '0')
      ..width = write(part?.width, '100%')
      ..height = write(part?.height, '100%');
  }

  void _fit() => _video.style.objectFit = switch (_shape.value) {
    PictureShape.fit => 'contain',
    PictureShape.zoom => 'cover',
    PictureShape.stretch => 'fill',
  };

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
    web.document.body!.prepend(_video);
    return _session = _WebSession(this, uri);
  }

  @override
  void setPictureShape(PictureShape shape) => _shape.value = shape;

  @override
  void rest() => _video.remove();

  /// Not gapless.
  @override
  void expect(NextSong? next) {}
}

class _WebSession implements PlayerSession {
  _WebSession(this._player, this._uri) {
    _on('loadedmetadata', () {
      _player._measure();
      _succeed(_ready);
    });
    _on('seeked', () => _succeed(_landed));
    _on('ended', () => _events.add(const PlayerEnded()));
    _on('error', _fail);
  }

  /// A server may still be busy with the beginning.
  static const _patience = Duration(seconds: 60);

  /// `MediaError.MEDIA_ERR_SRC_NOT_SUPPORTED`
  static const _isUnknown = 4;

  final WebPlayer _player;
  final Uri _uri;
  final _events = StreamController<PlayerEvent>.broadcast();
  final _ready = Completer<void>();
  final _ending = web.AbortController();
  Completer<void>? _landed;

  web.HTMLVideoElement get _video => _player._video;

  void _on(String event, void Function() onEvent) => _video.addEventListener(
    event,
    ((web.Event _) => onEvent()).toJS,
    web.AddEventListenerOptions(signal: _ending.signal),
  );

  static void _succeed(Completer<void>? waiting) => waiting?.isCompleted ?? true ? null : waiting!.complete();

  void _fail() {
    final error = _video.error;
    final (reason, isRefusal) = ('${error?.code} ${error?.message}', error?.code == _isUnknown);
    final failure = PlayerException(reason, isRefusal: isRefusal);
    for (final waiting in [_ready, ?_landed]) {
      if (!waiting.isCompleted) {
        return waiting.completeError(failure);
      }
    }
    _events.add(PlayerFailed(reason, isRefusal: isRefusal));
  }

  Future<void> _wait(Completer<void> waiting) =>
      waiting.future.timeout(_patience, onTimeout: () => throw const PlayerException('Nothing came'));

  @override
  Stream<PlayerEvent> get events => _events.stream;

  @override
  Future<void> prepare({Duration? start}) {
    _video.src = '$_uri';
    return _wait(_ready);
  }

  @override
  Future<void> play() async {
    try {
      await _video.play().toDart;
    } on Object catch (error) {
      // Without a press before, no page may make a sound. Closing it meanwhile ends up here as well.
      if (!_ending.signal.aborted) {
        _player._logger.debug('The browser does not let it play: $error');
        _events.add(const PlayerInterrupted());
      }
    }
  }

  @override
  Future<void> pause() async => _video.pause();

  @override
  Future<void> seek(Duration position, {Duration early = Duration.zero, Duration late = Duration.zero}) async {
    final landed = _landed = Completer();
    _video.currentTime = position.inMicroseconds / Duration.microsecondsPerSecond;
    await _wait(landed);
  }

  /// Safari alone lets a page choose.
  @override
  Future<bool> selectAudio(int? Function(int count) find) async => false;

  @override
  Future<List<InnerTrack>> listSubtitles() async => const [];

  @override
  Stream<List<InnerPiece>> readSubtitles(int place) => const Stream.empty();

  @override
  Future<bool> setSpeed(double speed) async {
    _video.playbackRate = speed;
    return true;
  }

  @override
  Future<Duration> getPosition() async => _toDuration(_video.currentTime);

  static Duration _toDuration(double seconds) =>
      Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());

  @override
  Future<ShownRange?> getShownRange() async => null;

  @override
  Future<PictureWork?> getPictureWork() async => null;

  @override
  Future<PlayedSound?> getPlayedSound() async => null;

  @override
  Future<Arrival> getArrival() async {
    final now = _video.currentTime;
    final ranges = _video.buffered;
    for (var at = 0; at < ranges.length; at++) {
      if (ranges.start(at) <= now && now <= ranges.end(at)) {
        return Arrival(buffered: _toDuration(ranges.end(at) - now), kept: _toDuration(now - ranges.start(at)));
      }
    }
    return const Arrival(buffered: Duration.zero);
  }

  @override
  Future<void> setBitrate(int bitrate) async {}

  @override
  Future<void> setVolume(double volume) async => _video.volume = volume;

  @override
  Future<void> close() async {
    if (_ending.signal.aborted) {
      return;
    }

    _ending.abort();
    for (final waiting in [_ready, ?_landed]) {
      if (!waiting.isCompleted) {
        waiting
          ..future.ignore()
          ..completeError(const PlayerException('Closed'));
      }
    }
    if (_player._session == this) {
      _player
        .._session = null
        .._measure();
      _video
        ..pause()
        ..removeAttribute('src')
        // Lets go of what it has loaded, and of the line to the server.
        ..load();
    }
    unawaited(_events.close());
  }
}
