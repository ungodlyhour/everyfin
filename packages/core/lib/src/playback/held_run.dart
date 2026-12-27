import 'dart:math';

import '../constants.dart';

/// How fast a held key is.
enum RunPace { slow, fast, full }

/// Where a key that is held down takes the mark. That goes by the time since it began and by how much there is to cross, so
/// it is the same on every TV, however often that repeats a key.
class HeldRun {
  HeldRun({required this.from, required this.direction, required this.since, required Duration length})
    : _full = _seconds(length) / _seconds(scrubCrossing);

  /// From this one on somebody notices that it has become faster.
  static const _fast = scrubStartSpeed * 4;
  static final _growth = ln2 / _seconds(scrubDoubling);

  final Duration from;

  /// 1 on or -1 back.
  final int direction;

  /// On a clock that goes on evenly.
  final Duration since;

  /// These are seconds of the video for each second.
  final double _full;
  late final double _first = min(scrubStartSpeed, _full);
  late final double _fullAfter = log(_full / _first) / _growth;

  /// Where it is at that [time], and how fast it goes there. That can be past the ends of the video.
  ({Duration place, double speed}) at(Duration time) {
    final after = _seconds(time - since);
    final isFull = after >= _fullAfter;
    final speed = isFull ? _full : _first * exp(_growth * after);
    final far = (speed - _first) / _growth + (isFull ? (after - _fullAfter) * _full : 0);
    return (
      place: from + Duration(microseconds: (far * Duration.microsecondsPerSecond).round()) * direction,
      speed: speed,
    );
  }

  RunPace paceAt(Duration time) => switch (at(time).speed) {
    final speed when speed >= _full => RunPace.full,
    >= _fast => RunPace.fast,
    _ => RunPace.slow,
  };

  static double _seconds(Duration duration) => duration.inMicroseconds / Duration.microsecondsPerSecond;
}
