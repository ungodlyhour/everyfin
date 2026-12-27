import 'dart:async';

import '../constants.dart';
import '../observable.dart';
import 'held_run.dart';
import 'thumb.dart';

/// Where a hand on a line gets to. At live there is nothing newer.
typedef Aim = ({Duration place, bool isLive});

/// What a held key does right now: 1 on or -1 back, and how fast.
typedef RunSign = ({int direction, RunPace pace});

/// The mark on the line of something that plays. Keys and hands move the mark, and what plays goes there only once someone
/// has found the place they want.
///
/// A press is a skip. A held key runs, faster and faster. Once it is let go, presses are for coming closer: they are as long
/// as that speed asks for, and shorter with each turn.
///
/// A thumb on the touch surface of a remote takes the mark along, and nothing goes there before OK. It lies there all the
/// time, so nobody could tell when it has found the place.
abstract class LineMark {
  LineMark({required Duration Function() steady}) : _steady = steady;

  /// See [AppClock.steady].
  final Duration Function() _steady;

  /// Of what plays. A place in one title is none in the next.
  String? get itemId;
  bool get canSeek;
  Duration get position;
  bool get isPlaying;

  /// How much of it there is so far.
  Duration get length;

  /// The farthest place that the mark gets to.
  Duration get last;

  /// Whether more keeps coming in at its end, which is live then.
  bool get isComingIn;

  /// What pulls at a mark that comes near, in the order in which they come.
  List<Duration> get edges;

  /// Where a press by [skip] begins.
  Duration startOf(Duration skip) => position;

  /// How far a press goes, 1 on or -1 back.
  Duration skipOf(int direction);

  /// How long the hand has to rest after a skip before anything goes to the mark.
  Duration get rest;

  /// Where a jump to [place] ends.
  Duration landingFor(Duration place);

  void jumpTo(Duration place);

  void jumpToLive();

  /// Where the mark is. Null while it is not being moved. While a key is held this changes now and then, see [running].
  final target = Observable<Duration?>(null);

  /// Null while no key is held.
  final sign = Observable<RunSign?>(null);

  /// Whether a thumb moves the mark right now, or it glides on after one.
  final isSwept = Observable(false);
  Timer? _timer;

  /// Until then the hand has to rest.
  Duration _restsUntil = Duration.zero;

  /// Whether the mark is at the end of something that is still coming in. That end moves on while the hand rests.
  bool get isAtLive => _isAtLive && target.value != null;
  bool _isAtLive = false;

  /// What the mark and the key that is down belong to.
  String? _itemId;

  /// Whether a hand holds the mark, which then goes nowhere before that lets go.
  bool get isHeld => _isHeld && target.value != null;
  bool _isHeld = false;

  /// Whether a key looks for a place: it runs along the line, or has done so, and presses come closer now. A skip is less.
  bool get isSought => target.value != null && (_run != null || _rung != null);

  /// The way of the key that is down. A key does nothing more after OK and Back until it is pressed again.
  int? _down;

  /// When that key has to be heard of again. After this the word that it was let go is lost.
  Duration _downUntil = Duration.zero;

  HeldRun? _run;
  Duration _repeatedAt = Duration.zero;
  bool _isSilent = false;

  ThumbTouch? _thumb;
  ThumbGlide? _glide;

  /// Whether a thumb has taken the mark, which then waits for OK.
  bool get isByThumb => _isByThumb && target.value != null;
  bool _isByThumb = false;

  /// Where the mark really is. What is told of it can be live already, or where a jump there would end.
  Duration _place = Duration.zero;

  /// Where a run or a thumb had the mark, and when.
  final _told = <({Duration at, Duration place})>[];

  /// Which of [scrubSteps] a press takes, and the way of the last one. Null while a press is a skip.
  int? _rung;
  int _way = 0;

  /// How long the hand rests after the press of the key that is down, as long as that is a skip.
  Duration _pressRest = Duration.zero;

  /// One skip, for a button that says so.
  void move(int direction) => _press(direction, isSkip: true);

  /// The key for one way, 1 or -1, went down. What plays waits until it is let go, or it would go there before a slow
  /// keyboard says that the key is held. A line can have a [skip] and a [rest] of its own for its keys.
  void press(int direction, {Duration? skip, Duration? rest}) {
    _press(direction, skip: skip, rest: rest, least: firstRepeatTimeout);
    _down = isHeld ? null : direction;
    _downUntil = _steady() + firstRepeatTimeout;
  }

  void _press(int direction, {bool isSkip = false, Duration? skip, Duration? rest, Duration least = Duration.zero}) {
    _forgetLast();
    if (!canSeek || isHeld) {
      return;
    }

    final wanted = skip ?? skipOf(direction);
    if (_isEndless) {
      jumpTo(startOf(wanted * direction) + wanted * direction);
      return;
    }

    _endRun(_steady());
    _freeFromThumb();
    _rung = isSkip ? null : _rungAfter(direction);
    _way = direction;
    _pressRest = rest ?? this.rest;
    final step = (_rung == null ? wanted : scrubSteps[_rung!]) * direction;
    _put((target.value ?? startOf(step)) + step, direction: direction);
    _settle(_restAfterKey, least: least);
  }

  /// That key is still down. The run goes by the time since the first of these, and not by how many come.
  void repeat(int direction) {
    _forgetLast();
    if (_down != direction || !canSeek || isHeld) {
      return;
    }

    if (_isEndless) {
      return move(direction);
    }

    final now = _steady();
    _repeatedAt = now;
    _downUntil = now + keyRepeatTimeout;
    if (_run == null) {
      _run = HeldRun(from: target.value ?? position, direction: direction, since: now, length: length);
      _told.clear();
      _follow();
    }
  }

  /// That key was let go.
  void release(int direction) {
    _forgetLast();
    if (_down != direction) {
      return;
    }

    _down = null;
    final now = _steady();
    if (_run != null) {
      _endRun(now);
      _settle(_restAfterKey);
    } else if (target.value != null) {
      _settle(_restsUntil - now);
    }
  }

  /// Nobody knows how long it is, so there is no place on it for a mark.
  bool get _isEndless => length == Duration.zero && !isComingIn;

  /// Where the mark is at this moment, while a key or a thumb moves it. For drawing it in every frame.
  Duration? get running => switch (_run) {
    final HeldRun run => _clamp(run.at(_steady()).place),
    null when isSwept.value => _swept,
    null => null,
  };

  /// Tells where the run is, again and again.
  void _follow() {
    _forgetLast();
    final run = _run;
    if (run == null) {
      return;
    }

    final now = _steady();
    final isSilent = now - _repeatedAt > keyRepeatTimeout;
    // After a while in which the app was busy, what the remote has said meanwhile comes only now.
    if (isSilent && _isSilent) {
      _endRun(_repeatedAt, isExact: true);
      return _settle(_restAfterKey);
    }

    _isSilent = isSilent;
    final (:place, speed: _) = run.at(now);
    _put(place, direction: run.direction);
    _note(place, at: now);
    sign.value = (direction: run.direction, pace: run.paceAt(now));
    _timer?.cancel();
    _timer = Timer(scrubTelling, _follow);
  }

  void _note(Duration place, {required Duration at}) {
    _told.add((at: at, place: place));
    while (_told.length > 1 && _told[1].at <= at - handDelay) {
      _told.removeAt(0);
    }
  }

  Duration _toldAt(Duration time) => _told.lastWhere((told) => told.at <= time, orElse: () => _told.first).place;

  /// The mark stands at what was to be seen when the hand began to let go, unless the end of the run [isExact]. At an end of
  /// the video, and at live, nobody has gone too far. Nothing goes there yet, because the press of another key that ends the
  /// run moves the mark on.
  void _endRun(Duration time, {bool isExact = false}) {
    final run = _run;
    if (run == null) {
      return;
    }

    _run = null;
    _isSilent = false;
    final HeldRun(:from, :direction) = run;
    final (:place, :speed) = run.at(time);
    final isAtEnd = _clamp(place) != place || _isLive(place, direction);
    final seen = isAtEnd || isExact ? place : _toldAt(time - handDelay);
    // Held only a little too long, it was a press.
    final hasRun = seen != from;
    if (hasRun) {
      _rung = _rungFor(speed);
      _way = direction;
    }
    final found = hasRun && !isAtEnd ? _attract(seen, handScatter * speed) : seen;
    _put((found - from) * direction < Duration.zero ? from : found, direction: direction);
    sign.value = null;
  }

  Duration get _restAfterKey => _rung == null ? _pressRest : heldScrubDelay;

  int _rungFor(double speed) {
    final reach = scrubStepReach * speed;
    final rung = scrubSteps.indexWhere((step) => step <= reach);
    return rung < 0 || rung >= largestScrubSteps ? largestScrubSteps - 1 : rung;
  }

  int? _rungAfter(int direction) => switch (_rung) {
    final int rung when direction == -_way && rung < scrubSteps.length - 1 => rung + 1,
    final rung => rung,
  };

  /// Where the next press leads, back and on, once the mark stands after a run. Null while a press is a skip.
  ({Aim back, Aim on})? get steps {
    final place = target.value;
    if (place == null || _rung == null || _run != null || isSwept.value || isHeld) {
      return null;
    }

    Aim after(int direction) {
      final wanted = _clamp(place + scrubSteps[_rungAfter(direction)!] * direction);
      final isLive = _isLive(wanted, direction);
      return (place: landingFor(isLive ? last : wanted), isLive: isLive);
    }

    return (back: after(-1), on: after(1));
  }

  /// A thumb came down on the touch surface of the remote. Under it a mark that glides stands still.
  void touch(ThumbSpot spot) {
    _forgetLast();
    _endSweep();
    final now = _steady();
    // A run finds that out by itself, and more carefully.
    if (_run == null && now >= _downUntil) {
      _down = null;
    }
    _thumb = ThumbTouch(spot, at: now)..isSpent = _down != null;
  }

  /// That thumb has moved. Only [isOnLine] does it take the mark along. Returns what else it means, once until the next
  /// [touch].
  ThumbSwipe? slide(ThumbSpot spot, {required bool isOnLine}) {
    _forgetLast();
    final thumb = _thumb;
    if (thumb == null || thumb.isSpent) {
      return null;
    }

    final now = _steady();
    final step = thumb.moveTo(spot, at: now);
    if (thumb.hasMark) {
      if (!thumb.isStillAt(now)) {
        _sweep(step, speed: thumb.speedAt(now));
      }
      return null;
    }

    final swipe = thumb.swipe(grip: isByThumb ? thumbRest : thumbGrip);
    if (swipe == ThumbSwipe.along && isOnLine && canSeek && !isHeld && !_isEndless) {
      _give(thumb);
      return null;
    }

    thumb.isSpent = swipe != null;
    return swipe;
  }

  /// That thumb was lifted. After a fast one the mark glides on.
  void lift() {
    _forgetLast();
    final thumb = _thumb;
    _thumb = null;
    if (thumb == null || !thumb.hasMark || thumb.isSpent) {
      return;
    }

    final now = _steady();
    final speed = thumb.speedAt(now);
    if (speed.abs() > glideStart) {
      _glide = ThumbGlide(from: _place, speed: speed, since: now, length: length);
      isSwept.value = true;
      _followThumb();
    } else {
      _endSweep();
    }
  }

  /// From now on [thumb] has the mark, wherever that is.
  void _give(ThumbTouch thumb) {
    thumb.hasMark = true;
    _isByThumb = true;
    _rung = largestScrubSteps - 1;
    _way = 0;
    _place = target.value == null ? position : _place;
    _told.clear();
    _sweep(0, speed: 0);
  }

  void _sweep(double step, {required double speed}) {
    _place = _clamp(_place + sweepAt(speed, length: length) * step);
    _note(_place, at: _steady());
    if (!isSwept.value) {
      isSwept.value = true;
      _followThumb();
    }
  }

  Duration get _swept => _clamp(_glide?.at(_steady()) ?? _place);

  /// Tells where the thumb has the mark, again and again, until that stands still.
  void _followThumb() {
    _forgetLast();
    if (!isSwept.value) {
      return;
    }

    final now = _steady();
    if (_glide == null ? _thumb!.isStillAt(now) : now >= _glide!.end) {
      return _endSweep();
    }

    _putSwept(_swept);
    _timer?.cancel();
    _timer = Timer(scrubTelling, _followThumb);
  }

  /// So near to live it is live, also for a thumb that comes back from there.
  void _putSwept(Duration place) => _put(place, direction: 1);

  void _endSweep() {
    if (isSwept.value) {
      final place = _swept;
      _glide = null;
      isSwept.value = false;
      _putSwept(place);
      _awaitOk();
    }
  }

  /// A press ends what the thumb does, which has slipped a little for that.
  void _freeFromThumb() {
    _endSweep();
    if (_thumb case final ThumbTouch thumb when !thumb.isSpent) {
      thumb.isSpent = true;
      if (thumb.hasMark) {
        _putSwept(_toldAt(_steady() - pressSlip));
      }
    }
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
    _forgetLast();
    if (canSeek) {
      _letGo();
      _down = null;
      _isHeld = true;
      _tell(aim.place, isLive: aim.isLive);
    }
  }

  /// Moves the mark to [place], and what plays once the hand rests.
  void put(Duration place) {
    _forgetLast();
    _endRun(_steady());
    _freeFromThumb();
    _place = place;
    _tell(place);
    _settle(_rung == null ? rest : heldScrubDelay);
  }

  void _put(Duration place, {required int direction}) {
    final isLive = _isLive(place, direction);
    _place = _clamp(place);
    _tell(isLive ? last : _place, isLive: isLive);
  }

  void _tell(Duration place, {bool isLive = false}) {
    _isAtLive = isLive;
    target.value = landingFor(place);
  }

  bool _isLive(Duration place, int direction) => isComingIn && direction > 0 && last - place <= liveLag;

  /// Goes to the mark after a [rest], and while the key is down after [least] at the earliest. But not to one that a thumb
  /// has taken.
  void _settle(Duration rest, {Duration least = Duration.zero}) {
    if (_isByThumb) {
      return _awaitOk();
    }

    _restsUntil = _steady() + rest;
    _timer?.cancel();
    final wait = rest > least ? rest : least;
    wait > Duration.zero ? _timer = Timer(wait, _go) : _go();
  }

  /// Whoever watches on does not want to go there any more. After a pause that begins anew.
  void _awaitOk({Duration watched = Duration.zero}) {
    if (watched >= thumbPatience) {
      return cancel();
    }

    _timer?.cancel();
    _timer = Timer(thumbPatienceTick, () => _awaitOk(watched: isPlaying ? watched + thumbPatienceTick : Duration.zero));
  }

  /// Goes to the mark without waiting for the hand to rest.
  void confirm() {
    _forgetLast();
    _endRun(_steady(), isExact: true);
    _freeFromThumb();
    _down = null;
    _go();
  }

  void _go() {
    _forgetLast();
    if (target.value case final Duration place) {
      isAtLive ? jumpToLive() : jumpTo(place);
    }
    _forget();
  }

  void cancel() {
    _down = null;
    _forget();
  }

  /// The next title may have started since the mark was moved. Nothing that was begun in the last one goes on in it, nor
  /// does a key that is still down.
  void _forgetLast() {
    if (itemId != _itemId) {
      cancel();
      _itemId = itemId;
    }
  }

  void _forget() {
    _letGo();
    _isHeld = false;
    target.value = null;
  }

  /// Neither a key nor a thumb moves the mark any more.
  void _letGo() {
    _timer?.cancel();
    _run = null;
    _rung = null;
    sign.value = null;
    if (_isByThumb) {
      _isByThumb = false;
      _thumb?.isSpent = true;
    }
    _glide = null;
    isSwept.value = false;
  }

  Duration _clamp(Duration place) {
    if (place > last) {
      return last.isNegative ? Duration.zero : last;
    }

    return place.isNegative ? Duration.zero : place;
  }
}
