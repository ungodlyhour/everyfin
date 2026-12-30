import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import 'room.dart';

/// The top of every page on a Mac. No line parts it from the bar of the window above, so two clicks there where nothing else
/// is count as two on that bar.
class TitleStrip extends StatelessWidget {
  const TitleStrip({super.key, required this.onDoublePress, required this.child});

  final VoidCallback onDoublePress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final height = Room.of(context).topBar;
    return RawGestureDetector(
      excludeFromSemantics: true,
      behavior: HitTestBehavior.translucent,
      gestures: {
        _StripTap: GestureRecognizerFactoryWithHandlers<_StripTap>(
          _StripTap.new,
          (tap) => tap
            ..height = height
            ..onDoublePress = onDoublePress,
        ),
      },
      child: child,
    );
  }
}

/// Whatever lies within the page is asked first, so this gets only what nobody there wants.
class _StripTap extends TapGestureRecognizer {
  _StripTap() {
    onTap = _countPress;
  }

  double height = 0;
  VoidCallback? onDoublePress;

  late PointerDownEvent _press;

  /// The press right before this one, if it was for the strip too.
  PointerDownEvent? _before;
  PointerDownEvent? _last;

  /// Hears of each press on the page.
  @override
  void addPointer(PointerDownEvent event) {
    _press = event;
    _before = _last;
    _last = null;
    super.addPointer(event);
  }

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      event.localPosition.dy < height && !_isOverSomething(event) && super.isPointerAllowed(event);

  /// What can be pressed, pulled or marked says so with the picture of the mouse. This leaves that alone altogether, because
  /// a slider goes by the press itself, and marking text works otherwise as soon as another one waits for a press.
  static bool _isOverSomething(PointerDownEvent event) {
    final hits = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hits, event.position, event.viewId);
    return hits.path.any(
      (hit) => switch (hit.target) {
        MouseTrackerAnnotation(cursor: final SystemMouseCursor cursor) =>
          cursor != SystemMouseCursors.basic && cursor != SystemMouseCursors.none,
        _ => false,
      },
    );
  }

  void _countPress() {
    final before = _before;
    if (before == null ||
        _press.timeStamp - before.timeStamp > doublePressDelay ||
        (_press.position - before.position).distance > kDoubleTapTouchSlop) {
      _last = _press;
      return;
    }

    onDoublePress!();
  }
}
