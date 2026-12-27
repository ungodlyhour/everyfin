import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../input/remote.dart';
import 'observe.dart';
import 'way_back.dart';

/// Lets the keys go along a line. Left and right move its mark, OK sends what plays there at once, and Back leaves that
/// where it is, also while a hand holds the mark.
class MarkKeys extends StatelessWidget {
  const MarkKeys({
    super.key,
    required this.mark,
    required this.focusNode,
    required this.onSelect,
    required this.onFocusChange,
    this.skip,
    this.rest,
    required this.child,
  });

  final LineMark mark;
  final FocusNode focusNode;

  /// OK, while nobody has moved the mark.
  final VoidCallback onSelect;
  final ValueChanged<bool> onFocusChange;

  /// See [LineMark.press].
  final Duration? skip;
  final Duration? rest;
  final Widget child;

  bool _onPress(RemotePress press) {
    switch (press.key) {
      case RemoteKey.left:
        _move(press, -1);
      case RemoteKey.right:
        _move(press, 1);
      case RemoteKey.select:
        if (!press.isRepeat) {
          mark.target.value == null ? onSelect() : mark.confirm();
        }
      case _:
        return false;
    }
    return true;
  }

  void _move(RemotePress press, int direction) =>
      press.isRepeat ? mark.repeat(direction) : mark.press(direction, skip: skip, rest: rest);

  void _onRelease(RemoteKey key) => switch (key) {
    RemoteKey.left => mark.release(-1),
    RemoteKey.right => mark.release(1),
    _ => null,
  };

  void _onFocusChange(bool hasFocus) {
    if (!hasFocus) {
      // That a key was let go is told to whoever has the focus by then.
      mark
        ..release(-1)
        ..release(1);
    }
    onFocusChange(hasFocus);
  }

  @override
  Widget build(BuildContext context) => RemoteArea(
    focusNode: focusNode,
    onPress: _onPress,
    onRelease: _onRelease,
    onFocusChange: _onFocusChange,
    child: ObserveWhat(
      [mark.target],
      read: () => mark.target.value != null,
      builder: (_, isMoved) => BackForKeys(isKept: false, isBegun: isMoved, onBack: mark.cancel, child: child),
    ),
  );
}
