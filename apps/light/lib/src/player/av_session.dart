part of 'av_player.dart';

/// The TV forgot the file. Repeat the interrupted operation on a fresh open once visible.
class _Hidden implements Exception {}

class AvSession implements PlayerSession {
  AvSession._(
    this._owner,
    this._av,
    this._uri,
    this._offer, {
    required this.growing,
    required this.picture,
    required this.hasSound,
  });

  // Shorter than core's ordinary mid-film stall limit. A channel may still be waiting for its first piece.
  static const firstMovementLimit = Duration(seconds: 12);
  static const _closed = PlayerException('Closed');
  static const _still = PlayerException('AVPlayNoProgress');
  final AvPlayer _owner;
  final AvPlay _av;
  final Uri _uri;
  final _Offer? _offer;
  final bool growing;
  final ExpectedPicture? picture;
  final bool hasSound;

  final _events = StreamController<PlayerEvent>.broadcast();
  final _turns = PlayerTurns();
  PlayerException? _problem;
  Completer<void>? _visible;
  Completer<void>? _pending;
  Completer<void>? _releaseAfter;
  Completer<void>? _released;
  Timer? _limit;
  int _generation = 0;
  bool _openNow = false;
  bool _prepared = false;
  bool _ready = false;
  bool _playing = false;
  bool _paused = false;
  bool _silent = false;
  bool _checkingTracks = false;
  bool _buffering = false;
  bool _moved = false;
  Duration _beganAt = Duration.zero;
  int? _preparedAt;

  /// The last place it was sent to, and where that led. A picture cannot start anywhere, so every place in between leads
  /// there as well.
  ({int from, int to})? _reached;
  final _sinceOpen = Stopwatch()..start();
  Duration? _firstMovement;
  Timer? _watch;
  Duration _position = Duration.zero;
  Duration? _length;
  AvRect? _sent;
  String? _mode;
  double? _ratio;
  AvTrack? _audio;
  int? _selectedAudio;
  List<AvTrack> _text = const [];
  int? _selectedText;
  StreamController<List<InnerPiece>>? _words;

  @override
  Stream<PlayerEvent> get events => _events.stream;
  Duration? get duration => _length;
  bool get isBuffering => _buffering;
  Duration? get firstMovement => _firstMovement;

  // The server also uses live.m3u8 for a film of unknown length.
  bool get _isLive => _offer == null ? growing : _offer.source.isInfiniteStream == true;
  Duration get _startLimit => _isLive ? growingWaitLimit : firstMovementLimit;

  PlayerException _error(String name) => PlayerException(
    name,
    isRefusal: const {
      'NotSupportedError',
      'PLAYER_ERROR_NOT_SUPPORTED_FILE',
      'PLAYER_ERROR_NOT_SUPPORTED_FORMAT',
    }.contains(name),
  );

  T? _try<T>(T Function() call) {
    try {
      return call();
    } on Object {
      return null;
    }
  }

  Future<void> _open() async {
    if (_owner._closing case final closing?) {
      final released = closing._released!;
      if (released.isCompleted) {
        // The TV may have gone quiet without telling us the jump ended.
        closing._tryClose();
      } else {
        await released.future;
      }
      _check();
      if (_visible != null) return;
      if (_owner._closing != null) {
        const problem = PlayerException('AVPlayBusy');
        _fail(problem);
        throw problem;
      }
    }
    final generation = _generation;
    bool here() => generation == _generation;
    _openNow = true;
    try {
      _av.open(_uri.toString());
      _av.setListener(
        AvListener(
          time: (ms) {
            if (here()) _tick(ms);
          },
          buffering: (busy) {
            if (here()) _buffering = busy;
          },
          completed: () {
            if (here()) _finish(_closed, const PlayerEnded());
          },
          error: (name) {
            if (here()) _fail(_error(name));
          },
          resized: () {
            if (here() && _ready && _pending == null) _measure();
          },
          subtitle: (duration, text, image) {
            if (here() && _pending == null) _cue(duration, text, image);
          },
        ),
      );
      _check();
      _silent =
          _try(() {
            _av.setSilentSubtitle(true);
            return true;
          }) ??
          false;
      _place();
      _check();
    } on Object catch (error) {
      final problem = error is PlayerException ? error : _error(_av.errorName(error));
      _fail(problem);
      throw problem;
    }
  }

  void _place() {
    if (!_openNow || _pending != null) return;
    final ratio = _ratio;
    final stretch = _owner._shape == PictureShape.stretch;
    final rect = stretch || ratio == null ? _owner._frame : fitPicture(_owner._frame, ratio);
    final mode = stretch || ratio != null ? 'PLAYER_DISPLAY_MODE_FULL_SCREEN' : 'PLAYER_DISPLAY_MODE_AUTO_ASPECT_RATIO';
    try {
      if (rect != _sent) {
        _av.setDisplayRect(rect);
        _sent = rect;
      }
      if (mode != _mode) {
        _av.setDisplayMethod(mode);
        _mode = mode;
      }
    } on Object catch (error) {
      _fail(_error(_av.errorName(error)));
    }
  }

  void _check() {
    if (_problem case final problem?) throw problem;
  }

  /// The caller can leave before the TV answers. Only that answer may finish a deferred close.
  void _answered(Completer<void> answer) {
    if (_releaseAfter == answer) {
      _releaseAfter = null;
      _tryClose();
    }
  }

  Future<void> _wait(
    void Function(void Function() done, void Function(String) failed) begin, {
    required Duration limit,
    required PlayerException timeout,
  }) async {
    final answer = _pending = Completer<void>();
    final generation = _generation;
    final timer = Timer(limit, () {
      if (!answer.isCompleted) _fail(timeout);
    });
    try {
      begin(
        () {
          _answered(answer);
          if (!answer.isCompleted) answer.complete();
        },
        (name) {
          _answered(answer);
          if (!answer.isCompleted) answer.completeError(_error(name));
        },
      );
      await answer.future;
      _check();
      if (_generation != generation) throw _Hidden();
    } finally {
      timer.cancel();
      _pending = null;
    }
  }

  Future<T> _run<T>(Future<T> Function() call) => _turns.take(() async {
    while (true) {
      _check();
      try {
        if (_visible case final visible?) {
          await visible.future;
          continue;
        }
        if (!_openNow) {
          await _open();
          _check();
          if (!_openNow) continue;
        }
        if (_prepared && !_ready) {
          await _load();
          if (!_openNow) continue;
        }
        final result = await call();
        _check();
        return result;
      } on _Hidden {
        continue;
      } on PlayerException {
        rethrow;
      } on Object catch (error) {
        _check();
        final problem = _error(_av.errorName(error));
        _fail(problem);
        throw problem;
      }
    }
  });

  @override
  Future<void> prepare({Duration? start}) => _run(() async {
    if (_prepared) return;
    _position = start ?? Duration.zero;
    await _load();
    _prepared = true;
  });

  Future<void> _load() async {
    try {
      await _wait(_av.prepareAsync, limit: _startLimit, timeout: _still);
      _check();
      if (!_openNow) throw _Hidden();
      _ready = true;
      _measure();
      _check();
      if (_position > Duration.zero && (!growing || _prepared)) {
        _preparedAt = _position.inMilliseconds;
        await _jump(_position, Duration.zero, Duration.zero);
      } else if (growing) {
        // A channel can open well into the list without a seek.
        _position = Duration(milliseconds: _try(_av.getCurrentTime) ?? _position.inMilliseconds);
      }
      _beganAt = _position;
    } on PlayerException catch (error) {
      _fail(error);
      rethrow;
    }
  }

  void _measure() {
    final ms = _try(_av.getDuration);
    if (ms != null && ms > 0) _length = Duration(milliseconds: ms);
    final streams = _try(_av.getCurrentStreamInfo);
    if (streams != null && streams.isNotEmpty) {
      final video = streams.where((t) => t.type == 'VIDEO').firstOrNull;
      _audio = streams.where((t) => t.type == 'AUDIO').firstOrNull;
      final stored = video?.aspectRatio;
      final expected = picture?.aspectRatio;
      // Let AVPlay read the video aspect if the server did not give one.
      if (expected != null && expected > 0 && expected.isFinite) {
        _ratio = stored == null || (stored / expected - 1).abs() > 0.05 ? expected : stored;
      }
      _checkingTracks = (picture != null && video == null) || (hasSound && _audio == null);
    } else {
      _checkingTracks = picture != null || hasSound;
    }
    _place();
  }

  void _requireReady() {
    _check();
    if (!_ready) throw const PlayerException('Not prepared');
  }

  @override
  Future<void> play() {
    final generation = _generation;
    final wasHidden = _visible != null;
    return _run(() async {
      _requireReady();
      if (_playing) return;
      if (wasHidden || generation != _generation) {
        _events.add(const PlayerInterrupted());
        return;
      }
      _playing = true;
      _preparedAt = null;
      _paused = false;
      _av.play();
      _check();
      _measure();
      _check();
      if (_selectedAudio case final index? when _audio?.index != index) {
        _av.setSelectTrack('AUDIO', index);
      }
      _restoreText();
      _watchClock();
    });
  }

  @override
  Future<void> pause() => _run(() async {
    _requireReady();
    if (!_playing) return;
    _poll();
    _check();
    _playing = false;
    _paused = true;
    _watch?.cancel();
    _av.pause();
  });

  void _watchClock() {
    _watch?.cancel();
    if (!_playing || _moved) return;
    _watch = Timer(_startLimit, () {
      _poll();
      if (!_moved) _fail(_still);
    });
  }

  void _poll() {
    if (!_playing || _pending != null) return;
    final ms = _try(_av.getCurrentTime);
    if (ms != null) _tick(ms);
  }

  void _tick(int ms) {
    if (!_playing || _pending != null || ms <= 0) return;
    final at = Duration(milliseconds: ms);
    if (!_moved && at <= _position) return;
    if (_checkingTracks) {
      _measure();
      if (_problem != null) return;
      if (_checkingTracks) {
        _fail(const PlayerException('Missing video or audio', isRefusal: true));
        return;
      }
    }
    if (!_moved) {
      if (_firstMovement == null) _owner.onFirstMovement?.call();
      _firstMovement ??= _sinceOpen.elapsed;
      if (at - _beganAt >= const Duration(seconds: 1)) {
        _watch?.cancel();
        _moved = true;
      }
    }
    _position = at;
  }

  @override
  Future<Duration> getPosition() async {
    _check();
    _poll();
    _check();
    return _position;
  }

  /// A channel may have lost its first pieces since the last jump. Its clock stays relative
  /// to the beginning of the list, even when the left edge of this range moves.
  ({int start, int end})? _window() {
    final times = _try(() => _av.getStreamingProperty('GET_LIVE_DURATION'))?.split('|');
    if (times == null || times.length != 2) return null;
    final (start, end) = (int.tryParse(times.first), int.tryParse(times.last));
    if (start == null || end == null || start < 0 || end <= start) return null;
    _length = Duration(milliseconds: end);
    return (start: start, end: end);
  }

  @override
  Future<void> seek(Duration position, {Duration early = Duration.zero, Duration late = Duration.zero}) =>
      _run(() async {
        // Core confirms the start it gave prepare. The nearest picture may be a little to either side.
        final prepared = _preparedAt;
        _preparedAt = null;
        if (prepared != position.inMilliseconds) await _jump(position, early, late);
      });

  Future<void> _jump(Duration position, Duration early, Duration late) async {
    _requireReady();
    if (position.isNegative) throw const PlayerException('Before the beginning');
    final target = position.inMilliseconds;
    final before = _try(_av.getCurrentTime);
    if (growing) {
      final window = _window();
      if (window != null && (target < window.start || target > window.end)) {
        throw const PlayerException('Outside the live window');
      }
    } else {
      if (position > (_length ?? position)) throw const PlayerException('Past the end');
      if (position == _position && before == target) return;
    }
    _watch?.cancel();
    try {
      await _wait(
        (done, failed) => _av.seekTo(target, done, failed),
        limit: seekLimit,
        timeout: const PlayerException('AVPlaySeekTimeout'),
      );
      _requireReady();
      final actual = _av.getCurrentTime();
      if (!_prepared && actual == 0 && target > 1) throw _still;
      // Core corrects the landing for a film it planned. A standalone seek or a live window
      // still needs the requested latitude. No movement at all is a refusal in either case, unless this leads here.
      final canCorrect = !_prepared || (_offer != null && !growing);
      final isHere = switch (_reached) {
        (:final from, :final to) => actual == before && to == actual && (target - from) * (target - to) <= 0,
        null => false,
      };
      if ((!canCorrect || actual == before && !isHere) &&
          (actual - target).abs() > 1 &&
          (actual < target - early.inMilliseconds || actual > target + late.inMilliseconds)) {
        throw const PlayerException('Missed seek');
      }
      _reached = isHere ? _reached : (from: target, to: actual);
      _position = Duration(milliseconds: actual);
      _beganAt = _position;
      _words?.add([InnerJump(_position)]);
    } finally {
      _place();
      _watchClock();
    }
  }

  @override
  Future<bool> selectAudio(int? Function(int count) find) => _run(() async {
    _requireReady();
    // After prepareAsync Samsung only lists all tracks once play has begun. In READY
    // we can confirm the current one if its language identifies it unambiguously.
    if (!_playing && !_paused) {
      final file = _offer?.source.audioStreams.where((s) => s.isExternal != true).toList();
      final language = shortLanguage(_audio?.language);
      if (file == null || language == null) return false;
      final same = file.where((s) => shortLanguage(s.language) == language);
      return same.length == 1 && find(file.length) == file.indexOf(same.single);
    }
    final tracks = _try(_av.getTotalTrackInfo)?.where((t) => t.type == 'AUDIO').toList();
    if (tracks == null) return false;
    final place = find(tracks.length);
    if (place == null || place < 0 || place >= tracks.length) return false;
    final wanted = tracks[place];
    if (wanted.index != _audio?.index) {
      if (!_playing) return false;
      try {
        _av.setSelectTrack('AUDIO', wanted.index);
      } on Object {
        return false;
      }
    }
    _selectedAudio = wanted.index;
    _audio = wanted;
    return true;
  });

  @override
  Future<List<InnerTrack>> listSubtitles() async {
    if (!_silent || (!_playing && !_paused) || _pending != null) return const [];
    _text = _try(_av.getTotalTrackInfo)?.where((t) => t.type == 'TEXT').toList() ?? const [];
    return [for (final track in _text) track.subtitle];
  }

  @override
  Stream<List<InnerPiece>> readSubtitles(int place) {
    late final StreamController<List<InnerPiece>> words;
    words = StreamController(
      onListen: () {
        if (_words != null ||
            place < 0 ||
            place >= _text.length ||
            _text[place].subtitle.kind == null ||
            _pending != null ||
            (!_playing && !_paused)) {
          words.addError(const PlayerException('Subtitle track unavailable'));
          unawaited(words.close());
          return;
        }
        _words = words;
        _selectedText = _text[place].index;
        _restoreText();
      },
      onCancel: () {
        if (_words == words) {
          _words = null;
          _selectedText = null;
        }
      },
    );
    return words.stream;
  }

  void _restoreText() {
    if (_selectedText case final index?) {
      try {
        if (!_silent) throw const PlayerException('Subtitles cannot be hidden');
        _av.setSelectTrack('TEXT', index);
      } on Object {
        _words?.addError(const PlayerException('Subtitle track unavailable'));
      }
    }
  }

  void _cue(int ms, String text, bool isPicture) {
    if (_words == null || (!_playing && !_paused)) return;
    if (isPicture) {
      _words?.addError(const PlayerException('Picture subtitle'));
      return;
    }
    _poll();
    if (_problem != null) return;
    _words?.add([
      InnerCue(
        start: _position,
        end: ms > 0 ? _position + Duration(milliseconds: ms) : null,
        text: text,
      ),
    ]);
  }

  @override
  Future<bool> setSpeed(double speed) async {
    _check();
    return speed == 1;
  }

  @override
  Future<ShownRange?> getShownRange() async => null;
  @override
  Future<PictureWork?> getPictureWork() async => null;
  @override
  Future<PlayedSound?> getPlayedSound() async => _audio?.sound;
  @override
  Future<Arrival> getArrival() async => Arrival(buffered: _buffering ? Duration.zero : null);

  @override
  Future<void> setBitrate(int bitrate) async => _check();

  // AVPlay has no private volume. Never change the volume of the TV.
  @override
  Future<void> setVolume(double volume) async => _check();

  void _hide() {
    _visible = Completer<void>();
    _poll();
    if (_problem != null) return;
    if (!_paused) _events.add(const PlayerInterrupted());
    _release(_Hidden());
  }

  void _show() {
    _visible?.complete();
    _visible = null;
    if (_prepared) _run(() async => _requireReady()).ignore();
  }

  void _release(Object cause) {
    _generation++;
    _watch?.cancel();
    if (_pending case final pending? when !pending.isCompleted) pending.completeError(cause);
    _ready = _playing = _paused = _buffering = _moved = false;
    _preparedAt = null;
    _sent = null;
    _mode = null;
    _audio = null;
    _text = const [];
    if (_openNow) {
      _openNow = false;
      if (!_tryClose()) {
        _releaseAfter = _pending;
        _owner._closing = this;
        final closing = _released = Completer<void>();
        _limit = Timer(seekLimit, () {
          if (!_tryClose()) closing.complete();
        });
      }
    }
  }

  bool _tryClose() {
    _try(_av.stop);
    try {
      _av.close();
    } on Object {
      return false;
    }
    _limit?.cancel();
    _releaseAfter = null;
    final closing = _released;
    _released = null;
    _owner._closing = null;
    if (closing != null && !closing.isCompleted) closing.complete();
    return true;
  }

  void _fail(PlayerException problem) {
    if (_problem != null) return;
    if (problem == _still) _owner._frozen = _offer?.item;
    if (!_isLive && !_moved && (problem == _still || _offer?.retry == true)) _owner._stalled = _offer;
    _finish(problem, _prepared ? PlayerFailed(problem.reason, isRefusal: problem.isRefusal) : null);
  }

  void _finish(PlayerException problem, [PlayerEvent? event]) {
    if (_problem != null) return;
    _problem = problem;
    _owner._current = null;
    _release(problem);
    _visible?.complete();
    _visible = null;
    if (event != null) _events.add(event);
    unawaited(_events.close());
    unawaited(_words?.close());
  }

  @override
  Future<void> close() async => _finish(_closed);
}
