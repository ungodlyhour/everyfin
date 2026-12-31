import 'dart:math';

import 'constants.dart';

/// How far a press goes, in steps: the longer the key is held, the further. One entry for each pace.
class Strides {
  Strides(this._paces);

  final List<int> _paces;
  int _held = 0;

  int take({required bool isRepeat}) {
    _held = isRepeat ? _held + 1 : 0;
    return _paces[min(_held ~/ repeatsPerStride, _paces.length - 1)];
  }

  /// The key was let go.
  void rest() => _held = 0;
}

/// How far a press goes in a list. A short one goes row by row, and the longer it is, the faster a held key covers it.
class RowStrides {
  /// Lists shorter than this many rows are moved through one by one.
  static const _rowsPerStep = 50;

  final _strides = Strides(const [1, 1, 3, 10, 30, 100, 200]);

  int take({required bool isRepeat, required int count}) =>
      min(_strides.take(isRepeat: isRepeat), max(1, count ~/ _rowsPerStep));

  /// The key was let go.
  void rest() => _strides.rest();
}
