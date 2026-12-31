import 'dart:math';

import '../strides.dart';

/// Where the arrows lead among pictures close together. A key that stays down goes further with each press, and stops at
/// either end rather than run on into what is there.
class PhotoWalk {
  final _strides = Strides(const [1, 2, 4, 8]);

  /// The place that a press goes to from [index], which can be the same. Null when it leads out of the pictures.
  int? step(
    int index, {
    required int total,
    required int columns,
    int right = 0,
    int down = 0,
    required bool isRepeat,
  }) {
    final stride = _strides.take(isRepeat: isRepeat);
    final column = index % columns;
    final row = index ~/ columns;
    if (down == 0) {
      final isOpen = column + right >= 0 && column + right < columns && index + right < total;
      return isOpen ? index + right : index;
    }

    final rows = down < 0 ? row : (total - 1) ~/ columns - row;
    if (rows <= 0) {
      return isRepeat ? index : null;
    }

    // The last row may be shorter.
    return min(index + down * columns * min(stride, rows), total - 1);
  }
}
