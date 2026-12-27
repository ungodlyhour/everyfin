import 'dart:async';

import '../constants.dart';
import '../observable.dart';

/// Where a hand on a line gets to. At live there is nothing newer.
typedef Aim = ({Duration place, bool isLive});

/// The mark on the line of something that plays. Keys and hands move the mark, and what plays goes there only once someone
/// has found the place they want.
abstract class LineMark {
  /// Of what plays. A place in one title is none in the next.
  String? get itemId;
  bool get canSeek;
  Duration get position;

  /// How much of it there is so far.
  Duration get length;

  /// The farthest place that the mark gets to.
  Duration get last;

  /// Whether more keeps coming in at its end, which is live then.
  bool get isComingIn;

  /// What pulls at a mark that comes near, in the order in which they come.
  List<Duration> get edges;

  /// How far a press goes, 1 on or -1 back.
  Duration skipOf(int direction);

  /// How long the hand has to rest after a press before anything goes to the mark.
  Duration get rest;

  /// Where a jump to [place] ends.
  Duration landingFor(Duration place);

  void jumpTo(Duration place);

  void jumpToLive();

  /// Where the mark is. Null while it is not being moved.
  final target = Observable<Duration?>(null);
  Timer? _settling;

  /// Whether the mark is at the end of something that is still coming in. That end moves on while the hand rests.
  bool get isAtLive => _isAtLive && target.value != null;
  bool _isAtLive = false;
  String? _itemId;
  int _repeats = 0;

  /// Whether a hand holds the mark, which then goes nowhere before that lets go.
  bool get isHeld => _isHeld && target.value != null;
  bool _isHeld = false;

  /// Goes one way, 1 or -1. Holding the key covers ground faster and faster.
  void move(int direction, {bool isRepeat = false}) {
    if (!canSeek) {
      return;
    }

    final skip = skipOf(direction);
    if (length == Duration.zero && !isComingIn) {
      jumpTo(position + skip * direction);
      return;
    }

    _repeats = isRepeat ? _repeats + 1 : 0;
    final from = target.value ?? position;
    final place = from + (isRepeat ? _speedUp(skip) : skip) * direction;
    final isLive = isComingIn && direction > 0 && last - place <= liveLag;
    put(isLive ? last : _clamp(place), isLive: isLive, delay: isRepeat ? heldScrubDelay : rest);
  }

  /// Where someone gets to who points at [wanted]. That is always a place there is, and exactly at one of the [edges]
  /// that is nearer than [reach].
  Aim aim(Duration wanted, {required Duration reach}) {
    final margin = reach > liveLag ? reach : liveLag;
    return isComingIn && length - wanted <= margin
        ? (place: landingFor(length), isLive: true)
        : (place: landingFor(_clamp(_attract(wanted, reach))), isLive: false);
  }

  /// Where marks are close together, the places between them can still be reached.
  Duration _attract(Duration wanted, Duration reach) {
    final edges = this.edges;
    final before = edges.where((edge) => edge <= wanted).lastOrNull;
    final after = edges.where((edge) => edge > wanted).firstOrNull;
    final most = before == null || after == null ? reach : (after - before) * largestPull;
    final limit = most < reach ? most : reach;
    if (before != null && wanted - before <= limit) {
      return before;
    }

    return after != null && after - wanted <= limit ? after : wanted;
  }

  /// Takes the mark along with a hand that holds it, until [confirm] or [cancel].
  void hold(Aim aim) {
    if (canSeek) {
      _isHeld = true;
      put(aim.place, isLive: aim.isLive);
    }
  }

  /// Moves the mark, and goes there after [delay]. Without one it waits for [confirm].
  void put(Duration place, {bool isLive = false, Duration? delay}) {
    _itemId = itemId;
    _isAtLive = isLive;
    target.value = landingFor(place);
    _settling?.cancel();
    _settling = delay == null ? null : Timer(delay, confirm);
  }

  /// Goes to the mark without waiting for the hand to rest.
  void confirm() {
    final place = target.value;
    final isLive = isAtLive;
    cancel();
    // The next title may have started meanwhile.
    if (place != null && itemId == _itemId) {
      isLive ? jumpToLive() : jumpTo(place);
    }
  }

  void cancel() {
    _settling?.cancel();
    _isHeld = false;
    target.value = null;
  }

  /// Never so fast that a short video is over in a blink.
  Duration _speedUp(Duration skip) {
    final fast = skip * (1 << (_repeats ~/ repeatsPerScrubStep).clamp(0, scrubDoublings));
    final limit = length ~/ fewestScrubSteps;
    return fast < limit ? fast : limit;
  }

  Duration _clamp(Duration place) {
    if (place > last) {
      return last.isNegative ? Duration.zero : last;
    }

    return place.isNegative ? Duration.zero : place;
  }
}
