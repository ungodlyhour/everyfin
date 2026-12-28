import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart' show VideoRangeType;
import 'package:web/web.dart' as web;

import '../shared/player_calls.dart';
import 'ask_browser.dart';
import 'piece_hole.dart';
import 'piece_stream.dart';

/// What a [VideoPlayer] is asked to open.
typedef Wanted = ({Uri uri, bool isGrowing, bool hasPicture, bool hasSound});

/// One video or song in the player that a browser has.
class WebSession implements PlayerSession {
  WebSession(
    this._video,
    this._wanted, {
    required PlaylistRelay relay,
    required void Function() onSize,
    required void Function() onPlayed,
    required void Function({required bool isDue}) onEnding,
    required void Function() onClosed,
  }) : _relay = relay,
       _onSize = onSize,
       _onPlayed = onPlayed,
       _onEnding = onEnding,
       _onClosed = onClosed {
    _video
      ..defaultPlaybackRate = 1
      ..playbackRate = 1;
    for (final event in ['loadedmetadata', 'loadeddata', 'canplay', 'seeked', 'progress']) {
      _on(event, _look);
    }
    _on('loadedmetadata', _onSize);
    _on('resize', _onSize);
    _on('timeupdate', () {
      _timeStart();
      _waitForEnd();
    });
    _on('waiting', () => _start = null);
    _on('ended', () => _isPlayWanted ? _end() : null);
    _on('error', () => unawaited(_explain()));
    _on('pause', _onPause);
    _on('play', _onPlay);
  }

  /// A server may still be busy with the beginning, or with the place of a jump.
  static const _patience = Duration(seconds: 60);

  /// For how long nothing of a file comes until its line counts as broken. Browsers wait on without a word.
  static const _droughtLimit = Duration(seconds: 10);
  static const _droughtStep = Duration(seconds: 1);

  /// How many seconds the sound goes on after a jump until the picture has to be there. Then no film has none for so long.
  static const _blindLimit = 3;

  static const _lastSecond = 1.0;

  /// How long something plays, in seconds, until it says well when it began to be heard.
  static const _settling = 0.5;

  /// A start that takes longer than this waited for something else than the way to the loudspeaker.
  static const _slowestStart = 0.5;

  /// Nobody sees the difference, and a jump would take a moment.
  static const _samePlace = 0.005;

  static const _closed = PlayerException('Closed');

  final web.HTMLVideoElement _video;
  final Wanted _wanted;
  final PlaylistRelay _relay;
  final void Function() _onSize;

  /// Hears that somebody had it play by a button of the browser.
  final void Function() _onPlayed;

  /// Hears that what follows has to begin, and that it was not to after all when somebody pauses or jumps just then.
  final void Function({required bool isDue}) _onEnding;
  final void Function() _onClosed;
  final _calls = PlayerCalls();
  final _events = StreamController<PlayerEvent>.broadcast();
  final _ending = web.AbortController();
  final _waits = <({bool Function() isSo, Completer<void> done})>{};
  Future<void>? _begun;
  Future<void>? _prepared;
  PieceStream? _pieces;
  PlayerException? _problem;
  Timer? _drought;
  Timer? _endSoon;

  /// When it was last told to play, in seconds, and from where. Null once [_startTime] is known, or cannot be.
  ({double at, double from})? _start;

  /// How many seconds it takes from there until it is heard. That is long with headphones that have no cable.
  double _startTime = 0;
  bool _isFollowed = false;

  /// Where it was sent last, and how many pictures there had been until then. Null once more have come.
  ({double to, int pictures})? _jump;
  bool _isPlayWanted = false;
  bool _isReady = false;
  bool _isOver = false;

  Uri get uri => _wanted.uri;

  web.HTMLVideoElement get video => _video;

  /// Whether nothing more comes of this, so that it has to be opened anew.
  bool get isDone => _calls.isClosed || _problem != null;

  /// Whether it is over, so that nobody can go on with it.
  bool get isOver => _isOver;

  void _on(String event, void Function() onEvent) => _video.addEventListener(
    event,
    ((web.Event _) => onEvent()).toJS,
    web.AddEventListenerOptions(signal: _ending.signal),
  );

  /// Completes as soon as [isSo], which is looked at with everything that the element says.
  Future<void> _until(bool Function() isSo) {
    if (_problem ?? (_calls.isClosed ? _closed : null) case final PlayerException problem) {
      return Future.error(problem);
    }

    final done = Completer<void>();
    _waits.add((isSo: isSo, done: done));
    _look();
    _skipHole();
    return done.future.timeout(_patience, onTimeout: () => throw const PlayerException('Nothing came'));
  }

  void _skipHole() {
    final pieces = _pieces;
    if (pieces == null || _waits.isEmpty || _video.readyState >= web.HTMLMediaElement.HAVE_CURRENT_DATA) {
      return;
    }

    if (findHoleEnd(_video.currentTime, had: _ranges, pieces: pieces.pieces) case final double end) {
      _video.currentTime = end;
    }
  }

  void _look() {
    for (final wait in {..._waits.where((wait) => wait.isSo())}) {
      _waits.remove(wait);
      wait.done.complete();
    }
  }

  void _endWaits(PlayerException problem) {
    final waits = {..._waits};
    _waits.clear();
    for (final wait in waits) {
      wait.done.completeError(problem);
    }
  }

  /// Said once. Whoever waits hears of it as well, but takes it for a place that nobody gets to, with everything else in order.
  void _fail(PlayerException problem, {bool isDecoderLost = false}) {
    if (isDone) {
      return;
    }

    _problem = problem;
    _stopWatching();
    if (_isReady) {
      _events.add(PlayerFailed(problem.reason, isRefusal: problem.isRefusal, isDecoderLost: isDecoderLost));
    }
    _endWaits(problem);
  }

  /// Browsers say the same of a file that they do not know and of one that is not there, so this asks the server.
  Future<void> _explain() async {
    final error = _video.error;
    final reason = '${error?.code} ${error?.message}';
    switch (error?.code) {
      case web.MediaError.MEDIA_ERR_SRC_NOT_SUPPORTED:
        final isThere = await _isThere();
        _fail(PlayerException(reason, isRefusal: isThere));
      case web.MediaError.MEDIA_ERR_DECODE:
        _fail(PlayerException(reason, isRefusal: !_isReady), isDecoderLost: _isReady);
      case _:
        _fail(PlayerException(reason));
    }
  }

  Future<bool> _isThere() async {
    final ending = web.AbortController();
    try {
      final asked = web.window.fetch('$uri'.toJS, web.RequestInit(signal: ending.signal)).toDart;
      return (await asked.timeout(_droughtLimit)).ok;
    } on Object {
      return false;
    } finally {
      // Nobody wants what is in it.
      ending.abort();
    }
  }

  /// Looks once a second whether it goes on, while it is meant to.
  void _watch() {
    _stopWatching();
    var (seen, since) = (_progress, 0);
    _drought = Timer.periodic(_droughtStep, (_) {
      final now = _progress;
      since = now == seen ? since + 1 : 0;
      seen = now;
      if (_droughtStep * since >= _droughtLimit && !_isWaitingWorthIt) {
        _fail(const PlayerException('Nothing comes any more'));
      } else if (_isBlind) {
        _fail(const PlayerException('No picture came after a jump', isRefusal: true));
      }
    });
  }

  /// hls.js says itself when pieces do not come, and those of a channel take their time. Not so without a way to the server.
  bool get _isWaitingWorthIt => !(_pieces?.isCutOff ?? !_wanted.isGrowing);

  /// Whether the picture stands still since the last jump while the sound goes on. Firefox before 160 did so with HEVC in an
  /// MKV. Out of sight a browser makes no pictures, and then this says nothing.
  bool get _isBlind {
    final jump = _jump;
    if (jump == null || web.document.hidden) {
      _jump = null;
      return false;
    }
    if (_shownPictures != jump.pictures || _video.videoWidth == 0) {
      _jump = null;
      return false;
    }

    return _video.currentTime - jump.to > _blindLimit;
  }

  int get _shownPictures => _video.getVideoPlaybackQuality().totalVideoFrames;

  /// Where it is, and how much waits to be shown.
  (double, Duration?) get _progress => (_video.currentTime, _findRange()?.ahead);

  void _stopWatching() {
    _drought?.cancel();
    _drought = null;
  }

  @override
  Stream<PlayerEvent> get events => _events.stream;

  /// Has what plays pieces get ready, which takes about 0.2 seconds. Until a channel is tuned in there is time for that.
  void begin() {
    if (PieceStream.isPossible && PieceStream.isAt(uri)) {
      _begun = _openPieces()..ignore();
    }
  }

  Future<void> _openPieces() async {
    await PieceStream.load();
    // Otherwise the element may be busy with something else by now.
    if (!_calls.isClosed) {
      _pieces = PieceStream.open(
        _video,
        uri,
        isGrowing: _wanted.isGrowing,
        relay: _relay,
        onPiece: _skipHole,
        onFailed: _fail,
      );
    }
  }

  /// A song that follows another is prepared before anybody opens it.
  @override
  Future<void> prepare({Duration? start}) =>
      _calls.run(() => _prepared ??= _prepare(_toSeconds(start ?? Duration.zero)));

  Future<void> _prepare(double start) async {
    if (_begun case final Future<void> begun) {
      await begun;
      _pieces?.begin(start);
    } else {
      _video.src = '$uri';
    }
    await _until(() => _video.readyState >= web.HTMLMediaElement.HAVE_METADATA);
    if (_wanted.hasPicture && _video.videoWidth == 0) {
      throw const PlayerException('No picture that this browser knows', isRefusal: true);
    }
    if (_pieces == null && start > 0) {
      _goTo(_clamp(start));
    }
    await _until(() => _isShown);
    if (_wanted.hasSound && _isMute) {
      throw const PlayerException('No sound that this browser knows', isRefusal: true);
    }
    _isReady = true;
  }

  bool get _isShown => !_video.seeking && _video.readyState >= web.HTMLMediaElement.HAVE_CURRENT_DATA;

  /// Whether the browser leaves out the sound, which it does without a word. Each has a name of its own for that.
  bool get _isMute => switch (_video) {
    _ when _video.has('audioTracks') => _video.audioTracks.length == 0,
    _ when _video.has('mozHasAudio') => !_video.mozHasAudio!,
    _ => false,
  };

  @override
  Future<void> play() => _calls.run(() async {
    _isPlayWanted = true;
    // It would begin again.
    if (_video.ended) {
      return _end();
    }

    _watch();
    if (_video.paused) {
      _start = (at: _now, from: _video.currentTime);
    }
    _video.play().toDart.then((_) {}, onError: _onPlayRefused).ignore();
  });

  /// Without a press before, no page may make a sound. Pausing or closing it meanwhile ends up here as well.
  void _onPlayRefused(Object error) {
    if (_isPlayWanted && !isDone && '$error'.contains('NotAllowed')) {
      _rest();
      _events.add(const PlayerInterrupted(needsPress: true));
    }
  }

  @override
  Future<void> pause() => _calls.run(() async {
    _rest();
    _video.pause();
  });

  /// Stands still for as long as somebody likes.
  void _rest() {
    _isPlayWanted = false;
    _stopWatching();
    _holdBack();
  }

  /// Stands at its beginning again, as if nobody had told it to play.
  void rewind() {
    _rest();
    _video.pause();
    _goTo(0);
  }

  /// Phones do so for a call, and some browsers have a button of their own.
  void _onPause() {
    if (_isPlayWanted && _video.paused && !_video.ended && !isDone) {
      _rest();
      _events.add(const PlayerInterrupted());
    }
  }

  void _onPlay() {
    if (!_isPlayWanted && !_video.paused && !isDone) {
      _isPlayWanted = true;
      _watch();
      _onPlayed();
    }
  }

  void _end() {
    if (!_isOver) {
      _isOver = true;
      _stopWatching();
      _follow();
      _events.add(const PlayerEnded());
    }
  }

  void _follow() {
    if (!_isFollowed) {
      _isFollowed = true;
      _onEnding(isDue: true);
    }
  }

  void _holdBack() {
    _endSoon?.cancel();
    _start = null;
    if (_isFollowed) {
      _isFollowed = false;
      _onEnding(isDue: false);
    }
  }

  static double get _now => web.window.performance.now() / Duration.millisecondsPerSecond;

  void _timeStart() {
    final start = _start;
    final played = _video.currentTime - (start?.from ?? 0);
    if (start == null || played < _settling) {
      return;
    }

    _start = null;
    final taken = _now - start.at - played / _video.playbackRate;
    _startTime = taken > _slowestStart ? 0 : max(taken, 0);
  }

  /// What follows a song begins with its last tone. It takes a while to be heard, and a browser only says that this one is over
  /// when it is, so this counts the last second.
  void _waitForEnd() {
    final left = _untilEnd;
    if (_wanted.hasPicture || _isFollowed || _video.paused || !(left < _lastSecond)) {
      return;
    }

    _endSoon?.cancel();
    _endSoon = Timer(_toDuration(max(left - _startTime, 0)), () {
      if (!isDone && !_video.paused) {
        _follow();
      }
    });
  }

  /// In seconds.
  double get _untilEnd => (_video.duration - _video.currentTime) / _video.playbackRate;

  @override
  Future<void> seek(Duration position, {Duration early = Duration.zero, Duration late = Duration.zero}) =>
      _calls.run(() async {
        final place = _clamp(_toSeconds(position));
        if (_wanted.isGrowing && place > _reach) {
          throw const PlayerException('It has not got that far');
        }

        _holdBack();
        _isOver = false;
        if (_video.seeking || (place - _video.currentTime).abs() > _samePlace) {
          _goTo(place);
        }
        await _until(() => _isShown);
      });

  void _goTo(double place) {
    _holdBack();
    _jump = (to: place, pictures: _shownPictures);
    _video.currentTime = place;
  }

  /// How far a video goes that is still being made, in seconds.
  double get _reach {
    final seekable = _video.seekable;
    return _pieces?.reach ?? (seekable.length == 0 ? 0 : seekable.end(seekable.length - 1));
  }

  double _clamp(double place) {
    final end = _wanted.isGrowing ? double.infinity : _video.duration;
    return end.isNaN ? place : min(place, end);
  }

  static double _toSeconds(Duration position) => position.inMicroseconds / Duration.microsecondsPerSecond;

  static Duration _toDuration(double seconds) =>
      Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round());

  /// Safari alone lets a page choose.
  @override
  Future<bool> selectAudio(int? Function(int count) find) => _calls.run(() async {
    final tracks = _video.has('audioTracks') ? _video.audioTracks : null;
    final wanted = tracks == null || tracks.length == 0 ? null : find(tracks.length);
    if (wanted == null) {
      return false;
    }

    for (var at = 0; at < tracks!.length; at++) {
      tracks[at].enabled = at == wanted;
    }
    return true;
  });

  @override
  Future<List<InnerTrack>> listSubtitles() async => const [];

  @override
  Stream<List<InnerPiece>> readSubtitles(int place) => const Stream.empty();

  @override
  Future<bool> setSpeed(double speed) => _calls.run(() async {
    _video.playbackRate = speed;
    return true;
  });

  @override
  Future<Duration> getPosition() => _calls.run(() async => _toDuration(_video.currentTime));

  /// What nobody may fail with. Null when there is nothing to tell.
  T? _ask<T>(T? Function() ask) {
    try {
      return isDone ? null : ask();
    } on Object {
      return null;
    }
  }

  @override
  Future<ShownRange?> getShownRange() async => _ask(() {
    if (_video.videoWidth == 0 || !_isShown) {
      return null;
    }

    final picture = web.VideoFrame(_video);
    try {
      final range = switch (picture.colorSpace.transfer) {
        // Firefox does not say.
        null => null,
        'pq' => VideoRangeType.hdr10,
        'hlg' => VideoRangeType.hlg,
        _ => VideoRangeType.sdr,
      };
      if (range == null) {
        return null;
      }

      final isConverted = range != VideoRangeType.sdr && !BrowserAbilities.hasHdrScreen;
      return (range: isConverted ? VideoRangeType.sdr : range, isConverted: isConverted);
    } finally {
      picture.close();
    }
  });

  @override
  Future<PictureWork?> getPictureWork() async => _ask(
    () => _video.videoWidth == 0
        ? null
        : (
            decoder: null,
            name: null,
            dropped: _video.getVideoPlaybackQuality().droppedVideoFrames,
            screenRate: null,
            tries: null,
            layers: null,
          ),
  );

  @override
  Future<PlayedSound?> getPlayedSound() async => _ask(() => _pieces?.sound);

  @override
  Future<Arrival> getArrival() async =>
      _ask(() {
        final range = _findRange();
        return Arrival(
          received: _pieces?.received,
          busy: _pieces?.busy,
          buffered: range?.ahead ?? Duration.zero,
          kept: range?.behind,
        );
      }) ??
      const Arrival();

  /// How much there is of the video around the place where it is.
  ({Duration behind, Duration ahead})? _findRange() {
    final now = _video.currentTime;
    final here = _ranges.where((range) => range.start <= now && now <= range.end).firstOrNull;
    return here == null ? null : (behind: _toDuration(now - here.start), ahead: _toDuration(here.end - now));
  }

  /// What the browser has, in seconds.
  List<Stretch> get _ranges {
    final ranges = _video.buffered;
    return [for (var at = 0; at < ranges.length; at++) (start: ranges.start(at), end: ranges.end(at))];
  }

  @override
  Future<void> setBitrate(int bitrate) async {}

  @override
  Future<void> setVolume(double volume) => _calls.run(() async => _video.volume = volume);

  @override
  Future<void> close() async {
    if (_calls.isClosed) {
      return;
    }

    _calls.close();
    _endSoon?.cancel();
    _ending.abort();
    _stopWatching();
    // Those who wait have heard of it.
    _prepared?.ignore();
    _endWaits(_closed);
    _pieces?.close();
    _video
      ..pause()
      ..removeAttribute('src')
      // Lets go of what it has loaded, and of the line to the server.
      ..load();
    _onClosed();
    unawaited(_events.close());
  }
}

extension on web.HTMLVideoElement {
  external bool? get mozHasAudio;
}
