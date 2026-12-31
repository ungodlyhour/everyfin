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
