import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import 'player/av_keys.dart';
import 'player_parts.dart';

PlayerParts browserParts() {
  final player = BrowserPlayer();
  return PlayerParts(player: player, capabilities: player.capabilities, keys: AvKeys());
}

/// For trying the pages on a computer. Only whole files the browser itself can play.
class BrowserPlayer implements VideoPlayer {
  final _video = web.HTMLVideoElement();

  bool _plays(String type) => _video.canPlayType(type).isNotEmpty;
  late final capabilities = PlaybackCapabilities(
    containers: ['mp4', 'm4v', 'webm'],
    video: [
      if (_plays('video/mp4; codecs="avc1.4D401F"')) const VideoSupport(codec: 'h264'),
      if (_plays('video/webm; codecs="vp9"')) const VideoSupport(codec: 'vp9'),
      if (_plays('video/webm; codecs="vp8"')) const VideoSupport(codec: 'vp8'),
    ],
    audioCodecs: [
      if (_plays('audio/mp4; codecs="mp4a.40.2"')) 'aac',
      if (_plays('audio/webm; codecs="opus"')) 'opus',
      if (_plays('audio/webm; codecs="vorbis"')) 'vorbis',
      if (_plays('audio/mpeg')) 'mp3',
    ],
    picksSound: false,
    speeds: const [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2],
    segmentFormat: SegmentFormat.fmp4,
    segmentVideoCodecs: const ['h264'],
    segmentAudioCodecs: const ['aac'],
  );

  @override
  Future<PlayerSession> open(
    Uri uri, {
    bool isGrowing = false,
    ExpectedPicture? picture,
    bool hasSound = false,
    bool isSoundAlone = false,
  }) async => _Video(uri);

  @override
  void expect(NextSong? next) {}
  @override
  void setPictureShape(PictureShape shape) {}
  @override
  void rest() {}
}

class _Video implements PlayerSession {
  _Video(this.uri) {
    video.onended = ((web.Event _) => _events.add(const PlayerEnded())).toJS;
    video.onerror = ((web.Event _) {
      const message = 'Video failed';
      if (_pending?.isCompleted == false) {
        _pending!.completeError(const PlayerException(message));
        _pending = null;
      } else {
        _events.add(const PlayerFailed(message));
      }
    }).toJS;
    web.document.body!.appendChild(video);
  }

  final Uri uri;
  final video = web.HTMLVideoElement();
  final _events = StreamController<PlayerEvent>.broadcast();
  Completer<void>? _pending;

  @override
  Stream<PlayerEvent> get events => _events.stream;

  Future<void> _wait(String event, void Function() begin) async {
    final done = _pending = Completer<void>();
    final ready = ((web.Event _) {
      if (!done.isCompleted) done.complete();
    }).toJS;
    video.addEventListener(event, ready);
    try {
      begin();
      await done.future.timeout(const Duration(seconds: 20), onTimeout: () => throw const PlayerException('Timed out'));
    } finally {
      video.removeEventListener(event, ready);
      _pending = null;
    }
  }

  @override
  Future<void> prepare({Duration? start}) => _wait('loadedmetadata', () => video.src = uri.toString());

  @override
  Future<void> play() async {
    try {
      await video.play().toDart;
    } on Object {
      if (video.error != null) throw const PlayerException('Video failed');
      if (!_events.isClosed) _events.add(const PlayerInterrupted(needsPress: true));
    }
  }

  @override
  Future<void> pause() async => video.pause();
  @override
  Future<void> seek(Duration position, {Duration early = Duration.zero, Duration late = Duration.zero}) =>
      _wait('seeked', () => video.currentTime = position.inMilliseconds / 1000);
  @override
  Future<Duration> getPosition() async => Duration(milliseconds: (video.currentTime * 1000).round());
  @override
  Future<void> setVolume(double volume) async => video.volume = volume;
  @override
  Future<bool> setSpeed(double speed) async {
    video.playbackRate = speed;
    return true;
  }

  @override
  Future<void> close() async {
    video.onended = video.onerror = null;
    if (_pending?.isCompleted == false) _pending!.completeError(const PlayerException('Closed'));
    video.pause();
    video.removeAttribute('src');
    video.load();
    video.remove();
    await _events.close();
  }

  @override
  Future<bool> selectAudio(int? Function(int count) find) async => false;
  @override
  Future<List<InnerTrack>> listSubtitles() async => const [];
  @override
  Stream<List<InnerPiece>> readSubtitles(int place) => const Stream.empty();
  @override
  Future<ShownRange?> getShownRange() async => null;
  @override
  Future<PictureWork?> getPictureWork() async => null;
  @override
  Future<PlayedSound?> getPlayedSound() async => null;
  @override
  Future<Arrival> getArrival() async => const Arrival();
  @override
  Future<void> setBitrate(int bitrate) async {}
}
