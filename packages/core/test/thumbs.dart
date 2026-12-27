import 'dart:math';

import 'package:core/core.dart';

/// Where a thumb is at a moment: after that many milliseconds, in widths of the touch surface to the right and down.
typedef ThumbMoment = (int, double, double);

/// A thumb on the touch surface of an Apple TV's remote, as the app hears of it: sixty times a second while it moves, now
/// and then a little late, and never quite steady.
///
/// Nobody here has such a remote. These are made by hand from what is known of thumbs: they begin and end a way softly, and
/// tremble by a hundredth of the surface or less.
class ThumbRecording {
  /// Goes from each place of the [way] to the next one. With [liftedAt] it leaves the surface in the middle of that.
  ThumbRecording(this.of, List<ThumbMoment> way, {int? liftedAt})
    : moments = [
        for (final moment in _record(way))
          if (moment.$1 <= (liftedAt ?? moment.$1)) moment,
      ];

  /// Exactly there.
  ThumbRecording.through(this.of, this.moments);

  final String of;
  final List<ThumbMoment> moments;

  static const _every = 16;
  static const _tremble = 0.004;

  static List<ThumbMoment> _record(List<ThumbMoment> way) {
    final chance = Random(7);
    final moments = <ThumbMoment>[];
    double tremble() => (chance.nextDouble() - 0.5) * 2 * _tremble;
    for (final (index, (start, x, y)) in way.indexed.take(way.length - 1)) {
      final (end, toX, toY) = way[index + 1];
      for (var time = start; time < end; time += _every + (chance.nextInt(12) == 0 ? _every : 0)) {
        final passed = (time - start) / (end - start);
        // The softest way there is from one place to another.
        final share = passed * passed * passed * (passed * (passed * 6 - 15) + 10);
        moments.add((time, x + (toX - x) * share + tremble(), y + (toY - y) * share + tremble()));
      }
    }
    return moments..add(way.last);
  }

  /// Lets a [mark] feel all of it, and time [pass] meanwhile. Returns what else it meant. Without [isLifted] the word that it was
  /// lifted is lost.
  List<ThumbSwipe> play(
    LineMark mark, {
    required void Function(Duration duration) pass,
    bool isOnLine = true,
    bool isLifted = true,
  }) {
    final meant = <ThumbSwipe>[];
    var passed = 0;
    for (final (index, (time, x, y)) in moments.indexed) {
      pass(Duration(milliseconds: time - passed));
      passed = time;
      if (index == 0) {
        mark.touch((x: x, y: y));
      } else if (mark.slide((x: x, y: y), isOnLine: isOnLine) case final ThumbSwipe swipe) {
        meant.add(swipe);
      }
    }
    if (isLifted) {
      mark.lift();
    }
    return meant;
  }

  /// The same to the other side.
  ThumbRecording get mirrored => ThumbRecording.through(of, [for (final (time, x, y) in moments) (time, -x, y)]);

  /// A thumb that was put down and lies there for a minute, while the hand around it moves a little.
  static final resting = ThumbRecording('a thumb that rests', const [
    (0, 0, 0),
    (9000, 0.04, 0.03),
    (21000, -0.05, 0.06),
    (38000, 0.06, -0.02),
    (60000, 0.02, 0.05),
  ]);

  /// Somebody takes the remote into the hand, or reaches for a button.
  static final brushing = ThumbRecording('a thumb that brushes over it', const [(0, 0, 0), (90, 0.13, 0.05)]);

  /// For a place that is near: a third of the surface in one second.
  static final slow = ThumbRecording('a slow thumb', const [(0, 0, 0), (1300, 0.55, 0.03), (1700, 0.55, 0.03)]);

  /// Across much of the surface, and it stays there.
  static final fast = ThumbRecording('a fast thumb', const [(0, 0, 0), (260, 0.7, -0.05), (700, 0.7, -0.05)]);

  /// Lifted while it is at its fastest.
  static final flick = ThumbRecording('a flick', const [(0, 0, 0), (240, 0.7, 0.05)], liftedAt: 130);

  static final up = ThumbRecording('a swipe up', const [(0, 0, 0), (180, 0.06, -0.45)]);
  static final down = ThumbRecording('a swipe down', const [(0, 0, 0), (180, -0.05, 0.45)]);

  /// Once around the ring in 1.2 seconds, from its top. The surface says every touch begins in its middle.
  static final circle = ThumbRecording.through('a circle on the ring', [
    for (var time = 0; time <= 1200; time += _every)
      (time, 0.42 * sin(2 * pi * time / 1200), 0.42 * (1 - cos(2 * pi * time / 1200))),
  ]);
}
