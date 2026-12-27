import 'dart:async';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/profile.dart';
import '../constants.dart';
import 'chapters.dart';
import 'line_mark.dart';
import 'offers.dart';
import 'playback.dart';
import 'queue_player.dart';
import 'viewing_settings.dart';

/// Moves along what plays here, also from chapter to chapter.
class Scrubber extends LineMark {
  Scrubber({required QueuePlayer player, required Profile profile, required super.steady})
    : _player = player,
      _profile = profile;

  final QueuePlayer _player;
  final Profile _profile;

  Playback get _playback => _player.playback;

  @override
  String? get itemId => _playback.state.value.item?.id;

  @override
  bool get canSeek => _player.canSeek;

  @override
  Duration get position => _playback.position.value;

  @override
  bool get isPlaying => _playback.state.value.phase == PlaybackPhase.playing;

  @override
  Duration get length {
    final PlaybackState(:duration, :isGrowing) = _playback.state.value;
    return isGrowing ? _playback.reach.value : duration;
  }

  @override
  Duration get last => isComingIn ? length : length - scrubMargin;

  @override
  bool get isComingIn => _playback.isComingIn;

  @override
  List<Duration> get edges => [
    for (final Chapter(:start) in _player.chapters.value) start,
    for (final Segment(:start, :end) in _player.parts.value) ...[start, end],
  ]..sort();

  @override
  Duration skipOf(int direction) => direction > 0 ? _profile.skipForwardLength : _profile.skipBackLength;

  @override
  Duration get rest => _playback.state.value.method == PlayMethod.directPlay ? fileScrubDelay : scrubDelay;

  @override
  Duration landingFor(Duration place) => _playback.landingFor(place);

  @override
  void jumpTo(Duration place) => unawaited(_jumpTo(place, hasToPlay: _hasToPlay));

  Future<void> _jumpTo(Duration place, {required bool hasToPlay}) async {
    await _player.seekTo(place);
    if (hasToPlay) {
      await _player.unpause();
    }
  }

  @override
  void jumpToLive() {
    if (_playback.isBehind) {
      unawaited(_player.catchUp());
    } else if (_hasToPlay) {
      unawaited(_player.unpause());
    }
  }

  /// Whoever sent it there with a thumb and OK wants to watch it.
  bool get _hasToPlay => isByThumb && _playback.isPaused.value;

  /// Goes to where the next chapter starts, or with -1 this one, and then the one before.
  void moveToChapter(int direction) {
    final from = target.value ?? position;
    final chapters = _player.chapters.value;
    if (!canSeek || chapters.length < 2) {
      return;
    }

    final margin = target.value == null ? restartLimit : Duration.zero;
    final place = direction > 0
        ? chapters.where((chapter) => chapter.start > from).firstOrNull?.start
        : chapters.where((chapter) => chapter.start < from - margin).lastOrNull?.start ?? Duration.zero;
    if (place != null) {
      put(place);
    }
  }

  /// For a book, whose files are parts of it like its chapters: past the last chapter, and before the first, it goes on to
  /// what comes after and before this in the queue.
  void moveToPart(int direction) {
    if (_hasChapterTowards(direction)) {
      return moveToChapter(direction);
    }

    unawaited(direction > 0 ? _player.next() : _player.previous());
  }

  /// Whether [moveToPart] leads anywhere but to the start of all there is.
  bool get hasParts => _player.chapters.value.length > 1 || _player.queue.state.value.entries.length > 1;

  /// Whether [moveToPart] can still go on.
  bool get hasPartAfter => _hasChapterTowards(1) || _player.queue.state.value.after != null;

  bool _hasChapterTowards(int direction) {
    final from = target.value ?? position;
    final chapters = _player.chapters.value;
    return chapters.length > 1 &&
        (direction > 0 ? chapters.last.start > from : from - chapters.first.start > restartLimit);
  }
}
