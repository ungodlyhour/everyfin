import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../accounts/profile.dart';
import '../library/item_facts.dart';
import '../library/library.dart';
import '../observable.dart';
import '../playback/playback.dart';
import '../playback/queue_player.dart';
import '../ports.dart';
import '../strides.dart';
import 'photo_reel.dart';
import 'photos.dart';

/// Why there is no picture to show.
enum PictureProblem {
  /// It is missing, or of a kind this device cannot show.
  broken,

  /// It may come later.
  serverAway,
}

/// What a press did.
enum PhotoTurn {
  /// Nobody knows yet what comes before or after.
  waiting,

  /// It is the first or the last one.
  atEnd,

  /// Pictures pass by faster than they load, so only their number is shown.
  passing,
  turned,
}

/// Pictures one after another, by hand or as a slideshow. Whoever draws them hears of each change by [revision].
class PhotoShow {
  PhotoShow({
    required this.load,
    this.first,
    bool isRunning = false,
    required this.photos,
    required this.library,
    required this.player,
    required this.profile,
    required this.logger,
    required this.restDelay,
    required this.loadPicture,
    required this.keepOnly,
    required this.isInFront,
    required this.play,
    this.onMove,
  }) : isRunning = Observable(isRunning) {
    _stops = [
      player.state.listen((_) => _onPlayer()),
      player.playback.state.listen((_) => _onPlayer()),
      photos.preferences.slideSeconds.listen((_) => _onTime()),
    ];
  }

  /// How long a picture that cannot be shown holds up a slideshow.
  static const _brokenTime = Duration(seconds: 1);

  final Future<PhotoReel> Function() load;

  /// On screen at once, while [load] finds the others.
  final BaseItemDto? first;
  final Photos photos;
  final Library library;
  final QueuePlayer player;
  final Profile profile;
  final Logger logger;

  /// How long a held key has to rest before pictures load again.
  final Duration restDelay;

  /// Returns what went wrong, or null when there is a picture to show.
  final Future<PictureProblem?> Function(BaseItemDto item) loadPicture;

  /// Gives back every picture but those of the items.
  final void Function(Iterable<BaseItemDto> items) keepOnly;

  /// No menu is over the pictures, and somebody can see them.
  final bool Function() isInFront;

  /// Plays a video in place: it comes up over the picture and gives way to it again.
  final void Function(BaseItemDto item, {required Duration from}) play;

  /// Told how far from the first picture someone has gone, in the order of the list.
  final void Function(int steps)? onMove;

  final revision = Observable(0);
  final Observable<bool> isRunning;
  late final List<void Function()> _stops;
  final _strides = Strides(const [1, 3, 10, 30]);

  /// Marked here since the list was loaded.
  final _favorites = <String, bool>{};

  /// Null until it is known where among the others the first picture is.
  PhotoReel? get reel => _reel;
  PhotoReel? _reel;
  int _firstIndex = 0;
  bool _isFinding = false;

  Exception? get failure => _failure;
  Exception? _failure;

  /// Why the picture on screen could not be loaded.
  PictureProblem? get problem => _problem;
  PictureProblem? _problem;

  int get direction => _direction;
  int _direction = 1;

  /// Pictures pass by faster than they load.
  bool get isPassing => _isPassing;
  bool _isPassing = false;

  /// The slideshow cannot go on from here for now.
  bool _isHeldUp = false;

  /// The slideshow goes on once the video is over.
  bool _isVideoPartOfShow = false;

  /// Videos in a row that could not be played.
  int _failedVideos = 0;
  Timer? _next;
  Timer? _again;
  Timer? _rest;

  /// Every change of picture takes a new number. Work that finds its number is old gives up.
  int _attempt = 0;
  bool _isClosed = false;

  BaseItemDto? get item => _reel == null ? first : _reel!.current;

  int get total => _reel?.total ?? 0;

  bool get isVideo => item?.type == BaseItemKind.video;

  bool get canPlay => isVideo && profile.canPlayMedia;

  /// A slideshow does not send its videos to another device or a group. There it shows just their picture.
  bool get _isShownVideo => canPlay && player.director == null;

  /// Whether the pictures change by themselves, which is worth looking at without a key.
  bool get isMoving => isRunning.value && !_isHeldUp && total > 1;

  bool isFavorite(BaseItemDto item) => _favorites[item.id] ?? item.isFavorite;

  void close() {
    _isClosed = true;
    _attempt++;
    for (final stop in _stops) {
      stop();
    }
    _next?.cancel();
    _again?.cancel();
    _rest?.cancel();
  }

  void _changed() => _isClosed ? null : revision.value++;

  /// Finds the pictures around the first one.
  Future<void> find() async {
    if (_isFinding) {
      return;
    }

    _isFinding = true;
    if (first case final BaseItemDto first) {
      unawaited(_loadFirst(first));
    }
    try {
      final reel = await load();
      if (_isClosed) {
        return;
      }

      _reel = reel;
      _firstIndex = reel.index;
      _changed();
      await _arrive();
    } on Exception catch (error, stack) {
      logger.error('Could not find the pictures', error, stack);
      _fail(error);
    } finally {
      _isFinding = false;
    }
  }

  Future<void> _loadFirst(BaseItemDto first) async {
    final problem = await loadPicture(first);
    if (_reel == null) {
      _problem = problem;
      _changed();
    }
  }

  void retry() {
    _endFailure();
    unawaited(_reel == null ? find() : _arrive());
  }

  /// Asks for the pictures again, for a screen of another size.
  void renew() {
    // A video of a slideshow plays, or has just ended, and to arrive there would start it again.
    final isPlaying = isRunning.value && _isShownVideo;
    if (_reel != null && !isPlaying) {
      unawaited(_arrive());
    }
  }

  /// Loads the picture at the new place, then the ones beside it.
  Future<void> _arrive() async {
    final attempt = ++_attempt;
    final reel = _reel!;
    _next?.cancel();
    _again?.cancel();
    await reel.ensure();
    if (attempt != _attempt) {
      return;
    }

    final item = reel.current;
    if (item == null) {
      _fail(reel.items.failure);
      return;
    }

    _endFailure();
    onMove?.call(reel.index - _firstIndex);
    // Before it is asked for, or it would have to wait for all those that somebody has only passed.
    keepOnly([item, ..._beside]);
    if (isRunning.value && _isShownVideo) {
      _playInShow();
      return;
    }

    final problem = await loadPicture(item);
    if (attempt != _attempt) {
      return;
    }

    _failedVideos = 0;
    _problem = problem;
    _isHeldUp = problem != null;
    _changed();
    if (problem == PictureProblem.serverAway) {
      _tryLater();
      return;
    }

    _advanceSoon(isBroken: problem != null);
    await reel.ensureBeside();
    if (attempt != _attempt) {
      return;
    }

    for (final other in _beside) {
      unawaited(loadPicture(other));
    }
  }

  List<BaseItemDto> get _beside => [?_reel!.at(_reel!.position.value + 1), ?_reel!.at(_reel!.position.value - 1)];

  void _fail(Exception? failure) {
    if (failure == null) {
      return _endFailure();
    }

    _failure = failure;
    _isHeldUp = true;
    _changed();
    if (failure is ServerUnreachable && !_isClosed) {
      _tryLater();
    }
  }

  void _endFailure() {
    _failure = null;
    _changed();
  }

  void _tryLater() {
    _again?.cancel();
    _again = Timer(retryDelay, () => unawaited(_reel == null ? find() : _arrive()));
  }

  void _onTime() {
    _changed();
    _advanceSoon();
  }

  void _advanceSoon({bool isBroken = false}) {
    _next?.cancel();
    if (isRunning.value && !_isVideoPartOfShow) {
      final time = isBroken ? _brokenTime : Duration(seconds: photos.preferences.slideSeconds.value);
      _next = Timer(time, () => unawaited(_advance()));
    }
  }

  /// Waits while nobody can see it, and for a slow picture rather than show an empty screen.
  Future<void> _advance() async {
    final reel = _reel;
    if (reel == null || !isInFront()) {
      return _advanceSoon();
    }

    final attempt = _attempt;
    final next = await reel.getNext();
    final problem = next == null || _isClosed ? null : await loadPicture(next);
    if (attempt != _attempt || !isRunning.value) {
      return;
    }

    final isServerAway = next == null ? reel.items.failure is ServerUnreachable : problem == PictureProblem.serverAway;
    if (isServerAway) {
      _isHeldUp = true;
      _changed();
      _next = Timer(retryDelay, () => unawaited(_advance()));
      return;
    }

    reel.advance();
    _change(direction: 1);
  }

  PhotoTurn move(int direction, {bool isRepeat = false}) {
    final reel = _reel;
    if (reel == null) {
      // Finding the others failed, so this is a good moment to try again.
      unawaited(find());
      return PhotoTurn.waiting;
    }

    final before = reel.position.value;
    reel.move(direction * _strides.take(isRepeat: isRepeat));
    if (reel.position.value == before) {
      return PhotoTurn.atEnd;
    }

    if (isRepeat) {
      _pass();
      return PhotoTurn.passing;
    }

    _change(direction: direction);
    return PhotoTurn.turned;
  }

  void _change({required int direction}) {
    _rest?.cancel();
    _direction = direction;
    _isPassing = false;
    _problem = null;
    _changed();
    unawaited(_arrive());
  }

  /// Loads nothing until the key is let go.
  void _pass() {
    _attempt++;
    _next?.cancel();
    _again?.cancel();
    _isPassing = true;
    _problem = null;
    _changed();
    _rest?.cancel();
    _rest = Timer(restDelay, () {
      _isPassing = false;
      _changed();
      unawaited(_arrive());
    });
  }

  void run() {
    isRunning.value = true;
    _isShownVideo ? _playInShow() : _advanceSoon();
  }

  void pause() {
    _next?.cancel();
    isRunning.value = false;
  }

  void playVideo() {
    final item = this.item!;
    _next?.cancel();
    _isVideoPartOfShow = false;
    play(item, from: player.getResumePoint(item, item.resumePosition));
  }

  void _playInShow() {
    _next?.cancel();
    _isVideoPartOfShow = true;
    play(item!, from: Duration.zero);
  }

  void _onPlayer() {
    if (!_isVideoPartOfShow) {
      return;
    }

    final state = player.state.value;
    final playback = player.playback.state.value;
    switch (state.phase) {
      case QueuePhase.idle:
        _isVideoPartOfShow = false;
        _failedVideos = 0;
        // Whoever leaves a video in the middle wants to do something else.
        playback.phase == PlaybackPhase.ended ? unawaited(_advance()) : pause();
      // The player itself waits for a server that is away.
      case QueuePhase.failed when state.failure is! ServerUnreachable:
      case QueuePhase.open
          when playback.phase == PlaybackPhase.failed && playback.problem != PlaybackProblem.serverUnreachable:
        _passOverVideo();
      case _:
    }
  }

  /// Like any other picture that cannot be shown, unless there is nothing but such videos.
  void _passOverVideo() {
    _isVideoPartOfShow = false;
    // Not at once, because the player is still telling others about it.
    scheduleMicrotask(() => unawaited(player.stop()));
    if (++_failedVideos < _reel!.total) {
      _advanceSoon(isBroken: true);
    } else {
      pause();
    }
  }

  Future<void> toggleFavorite() async {
    final item = this.item!;
    final isFavorite = !this.isFavorite(item);
    _favorites[item.id!] = isFavorite;
    _changed();
    try {
      await library.setFavorite(item.id!, isFavorite: isFavorite);
    } on Exception catch (error, stack) {
      logger.error('Could not mark the picture', error, stack);
      _favorites[item.id!] = !isFavorite;
      _changed();
    }
  }

  /// The picture on screen stays, only the ones around it change.
  void toggleShuffle() {
    final reel = _reel!;
    reel.isShuffled ? reel.unshuffle() : reel.shuffle();
    _changed();
    unawaited(_arrive());
  }
}
