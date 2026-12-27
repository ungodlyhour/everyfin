import 'dart:math';

import '../constants.dart';

/// Where a thumb is on the touch surface of a remote: to the right and down, in widths of that. It counts from anywhere.
typedef ThumbSpot = ({double x, double y});

/// What somebody means with a thumb that does not take a mark along.
enum ThumbSwipe { up, down, along }

/// A thumb on the touch surface of a remote, from when it comes down until it is lifted.
class ThumbTouch {
  ThumbTouch(this._from, {required Duration at})
    : _spot = _from,
      _moves = [(at: at, x: _from.x)],
      _around = _from.x,
      _wentAt = at;

  final ThumbSpot _from;
  ThumbSpot _spot;

  /// As many as it takes to know how fast it is.
  final List<({Duration at, double x})> _moves;

  /// Where it trembles, and since when.
  double _around;
  Duration _wentAt;

  /// Whether it has taken the mark.
  bool hasMark = false;

  /// Whether nothing more comes of it, wherever it goes.
  bool isSpent = false;

  bool isStillAt(Duration time) => time - _wentAt >= thumbStill;

  /// Returns how far that is to the side. One that lies still goes nowhere.
  double moveTo(ThumbSpot spot, {required Duration at}) {
    if ((spot.x - _around).abs() >= thumbTremble) {
      _around = spot.x;
      _wentAt = at;
    }
    final step = isStillAt(at) ? 0.0 : spot.x - _spot.x;
    _spot = spot;
    _moves.add((at: at, x: spot.x));
    while (_moves.length > 2 && at - _moves[1].at >= thumbWindow) {
      _moves.removeAt(0);
    }
    return step;
  }

  /// What it is about to do. Null as long as that may be nothing: to the side it has to go as far as [grip].
  ThumbSwipe? swipe({required double grip}) {
    final across = (_spot.x - _from.x).abs();
    final down = _spot.y - _from.y;
    if (across >= grip && across >= down.abs()) {
      return ThumbSwipe.along;
    }

    return switch (down) {
      _ when down.abs() < thumbGrip || down.abs() <= across => null,
      > 0 => ThumbSwipe.down,
      _ => ThumbSwipe.up,
    };
  }

  /// In widths for each second, and below zero to the left. A thumb that has come to rest is no longer fast, also when
  /// nothing more is heard of it.
  double speedAt(Duration time) {
    if (time - _moves.last.at >= thumbWindow) {
      return 0;
    }

    final passed = time - _moves.first.at;
    return passed > Duration.zero ? (_moves.last.x - _moves.first.x) / _seconds(passed) : 0;
  }
}

/// How far one width of the touch surface takes a mark in something of that [length], for a thumb with that [speed].
/// Twice as fast is always the same step more, because that is how a hand feels it.
Duration sweepAt(double speed, {required Duration length}) {
  final share = log(max(speed.abs(), slowThumb) / slowThumb) / log(fastThumb / slowThumb);
  return slowSweep * pow(_fastest(length), min(1, share));
}

/// How much farther a fast thumb goes than a slow one.
double _fastest(Duration length) => max(1, _seconds(length) * fastSweep / _seconds(slowSweep));

/// How a mark goes on by itself after a fast thumb was lifted: ever slower, and by the same rule as if the thumb was still
/// there.
class ThumbGlide {
  ThumbGlide({required this.from, required double speed, required this.since, required Duration length})
    : _direction = speed.sign,
      _speed = speed.abs().clamp(slowThumb, fastThumb),
      _length = length;

  final Duration from;
  final Duration since;
  final double _direction;
  final double _speed;
  final Duration _length;

  static final _slowing = _seconds(thumbGlide);

  /// It ends once it is as slow as a slow thumb.
  late final Duration end = since + thumbGlide * log(_speed / slowThumb);

  /// How far a width goes falls with the speed as well: by this power of it.
  late final double _power = 1 + log(_fastest(_length)) / log(fastThumb / slowThumb);
  late final double _all = _speed * _seconds(sweepAt(_speed, length: _length)) * _slowing / _power;

  Duration at(Duration time) {
    final after = _seconds((time < end ? time : end) - since);
    final far = _all * (1 - exp(-_power * after / _slowing));
    return from + Duration(microseconds: (far * _direction * Duration.microsecondsPerSecond).round());
  }
}

double _seconds(Duration duration) => duration.inMicroseconds / Duration.microsecondsPerSecond;
