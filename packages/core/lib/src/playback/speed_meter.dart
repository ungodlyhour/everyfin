import 'dart:math';

import '../constants.dart';

/// Tells from the pieces of a download how much the line carries once it is up to speed. The way to the server and back, and
/// the first moments in which every connection feels its way, say nothing about that.
class SpeedMeter {
  SpeedMeter(this._test, {required DateTime Function() now}) : _now = now, _askedAt = now();

  final SpeedTest _test;
  final DateTime Function() _now;
  final DateTime _askedAt;

  /// How much had come by when, over the last span.
  final _marks = <({DateTime at, int bytes})>[];
  int _bytes = 0;
  double _best = 0;

  /// Takes note of what has just come. Returns whether that is enough.
  bool add(int count) {
    final now = _now();
    _bytes += count;
    _marks.add((at: now, bytes: _bytes));
    // The last one from before the span stays, or it would be too short.
    while (_marks.length > 2 && now.difference(_marks[1].at) >= _test.span) {
      _marks.removeAt(0);
    }
    final isFull = now.difference(_marks.first.at) >= _test.span;
    if (isFull) {
      _best = max(_best, _rate(_marks.first, _marks.last));
    }
    return now.difference(_askedAt) >= _test.limit || (isFull && _isSteady(now));
  }

  bool _isSteady(DateTime now) {
    final middle = _marks.lastWhere((mark) => now.difference(mark.at) >= _test.span ~/ 2);
    final before = _rate(_marks.first, middle);
    return (_rate(middle, _marks.last) - before).abs() <= before * steadySpeed;
  }

  /// The most bits per second that the line kept up for all of the span, or what it did in less where all came sooner.
  int get speed {
    final isMoment = _marks.isEmpty || !_marks.last.at.isAfter(_marks.first.at);
    final speed = switch (_best) {
      > 0 => _best,
      _ when isMoment => _rate((at: _askedAt, bytes: 0), (at: _now(), bytes: _bytes)),
      _ => _rate(_marks.first, _marks.last),
    };
    return max(leastBitrate, speed.round());
  }

  static double _rate(({DateTime at, int bytes}) from, ({DateTime at, int bytes}) to) =>
      (to.bytes - from.bytes) * 8 * Duration.microsecondsPerSecond / max(1, to.at.difference(from.at).inMicroseconds);
}
