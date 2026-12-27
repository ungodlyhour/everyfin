import 'dart:math';

import '../constants.dart';

/// A hand that has taken hold of a line, in units of the page. On the line and near it, the mark is under the hand. The
/// farther the hand is above or below that, the less far a step to the side takes the mark.
class LineHold {
  LineHold({double? finest, this.zone = lineZone}) : finest = finest ?? double.infinity;

  /// How much of the line the smallest step is, for one unit of the page. Without it there is only one kind of step, and
  /// so there is on a line on which each is that small already.
  final double finest;

  /// How far above and below the middle of the line a hand is still on it.
  final double zone;

  /// Where the mark is, from 0 to 1.
  double get share => _share;
  double _share = 0;

  /// How far a step to the side goes, compared with one on the line.
  double get scale => _scale;
  double _scale = 1;

  double? _along;

  /// The hand is [along] from the beginning of a line of that [width], and [off] its middle, which has [room] above it.
  /// Returns whether the hand has come back to the line, and with it the mark from somewhere else.
  bool moveTo(double along, {required double off, required double width, required double room}) {
    final before = _along;
    _along = along;
    final away = off.abs() - zone;
    final coarsest = 1 / width;
    if (before == null || away <= 0 || finest >= coarsest) {
      final hasReturned = _scale < 1;
      _scale = 1;
      _share = (along / width).clamp(0, 1);
      return hasReturned;
    }

    _scale = pow(finest / coarsest, min(1, away / max(1, room * finestAt - zone))).toDouble();
    _share = (_share + (along - before) * coarsest * _scale).clamp(0, 1);
    return false;
  }
}
