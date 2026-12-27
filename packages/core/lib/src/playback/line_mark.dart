import 'dart:async';

import '../constants.dart';
import '../observable.dart';
import 'held_run.dart';

/// Where a hand on a line gets to. At live there is nothing newer.
typedef Aim = ({Duration place, bool isLive});

/// What a held key does right now: 1 on or -1 back, and how fast.
typedef RunSign = ({int direction, RunPace pace});

/// The mark on the line of something that plays. Keys and hands move the mark, and what plays goes there only once someone
/// has found the place they want.
///
/// A press is a skip. A held key runs, faster and faster. Once it is let go, presses are for coming closer: they are as long
/// as that speed asks for, and shorter with each turn.
abstract class LineMark {
  LineMark({required Duration Function() steady}) : _steady = steady;

  /// See [AppClock.steady].
  final Duration Function() _steady;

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

  HeldRun? _run;
  Duration _repeatedAt = Duration.zero;
  bool _isSilent = false;

  /// What was told of the run, and when.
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
  }

  void _press(
    int direction, {
    bool isSkip = false,
    Duration? skip,
    Duration? rest,
    Duration least = Duration.zero,
  }) {
    _forgetLast();
    if (!canSeek || isHeld) {
      return;
    }

    final wanted = skip ?? skipOf(direction);
    if (_isEndless) {
      jumpTo(position + wanted * direction);
      return;
    }

    _endRun(_steady());
    _rung = isSkip ? null : _rungAfter(direction);
    _way = direction;
    _pressRest = rest ?? this.rest;
    final step = _rung == null ? wanted : scrubSteps[_rung!];
    _put((target.value ?? position) + step * direction, direction: direction);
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
    if (_run == null) {
      _run = HeldRun(
        from: target.value ?? position,
        direction: direction,
        since: now,
        length: length,
      );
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

  /// Where the mark is at this moment, while a key is held. For drawing it in every frame.
  Duration? get running => switch (_run) {
    final HeldRun run => _clamp(run.at(_steady()).place),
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

  Duration _toldAt(Duration time) => _told
      .lastWhere((told) => told.at <= time, orElse: () => _told.first)
      .place;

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
    final found = hasRun && !isAtEnd
        ? _attract(seen, handScatter * speed)
        : seen;
    _put(
      (found - from) * direction < Duration.zero ? from : found,
      direction: direction,
    );
    sign.value = null;
  }

  Duration get _restAfterKey => _rung == null ? _pressRest : heldScrubDelay;

  int _rungFor(double speed) {
    final reach = scrubStepReach * speed;
    final rung = scrubSteps.indexWhere((step) => step <= reach);
    return rung < 0 || rung >= largestScrubSteps ? largestScrubSteps - 1 : rung;
  }

  int? _rungAfter(int direction) => switch (_rung) {
    final int rung when direction != _way && rung < scrubSteps.length - 1 =>
      rung + 1,
    final rung => rung,
  };

  /// Where the next press leads, back and on, once the mark stands after a run. Null while a press is a skip.
  ({Aim back, Aim on})? get steps {
    final place = target.value;
    if (place == null || _rung == null || _run != null || isHeld) {
      return null;
    }

    Aim after(int direction) {
      final wanted = _clamp(
        place + scrubSteps[_rungAfter(direction)!] * direction,
      );
      final isLive = _isLive(wanted, direction);
      return (place: landingFor(isLive ? last : wanted), isLive: isLive);
    }

    return (back: after(-1), on: after(1));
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
    final most = before == null || after == null
        ? reach
        : (after - before) * largestPull;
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
    _tell(place);
    _settle(_rung == null ? rest : heldScrubDelay);
  }

  void _put(Duration place, {required int direction}) {
    final isLive = _isLive(place, direction);
    _tell(isLive ? last : _clamp(place), isLive: isLive);
  }

  void _tell(Duration place, {bool isLive = false}) {
    _isAtLive = isLive;
    target.value = landingFor(place);
  }

  bool _isLive(Duration place, int direction) =>
      isComingIn && direction > 0 && last - place <= liveLag;

  /// Goes to the mark after a [rest], and while the key is down after [least] at the earliest.
  void _settle(Duration rest, {Duration least = Duration.zero}) {
    _restsUntil = _steady() + rest;
    _timer?.cancel();
    final wait = rest > least ? rest : least;
    wait > Duration.zero ? _timer = Timer(wait, _go) : _go();
  }

  /// Goes to the mark without waiting for the hand to rest.
  void confirm() {
    _forgetLast();
    _endRun(_steady(), isExact: true);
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

  /// No key moves the mark any more.
  void _letGo() {
    _timer?.cancel();
    _run = null;
    _rung = null;
    sign.value = null;
  }

  Duration _clamp(Duration place) {
    if (place > last) {
      return last.isNegative ? Duration.zero : last;
    }

    return place.isNegative ? Duration.zero : place;
  }
}
