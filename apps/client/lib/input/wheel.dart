import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import 'hands.dart';
import 'trackpad_input.dart';

/// Turns the wheel for something that goes step by step, instead of a list that scrolls.
class WheelSteps extends StatefulWidget {
  const WheelSteps({super.key, required this.onStep, required this.child});

  /// With 1 for down and -1 for up. Null where there is nothing to turn.
  final void Function(int direction)? onStep;
  final Widget child;

  @override
  State<WheelSteps> createState() => _WheelStepsState();
}

class _WheelStepsState extends State<WheelSteps> with TrackpadTarget {
  double _turned = 0;
  double _pan = 0;

  @override
  bool canMove(Axis axis, double by) => axis == Axis.vertical;

  @override
  void begin() => _pan = 0;

  @override
  void move(Offset by, {required bool turned}) {
    _pan += by.dy;
    while (_pan.abs() >= wheelNotch) {
      final step = _pan.sign.toInt();
      _pan -= step * wheelNotch;
      widget.onStep?.call(step);
    }
  }

  @override
  void end(Offset speed) {}

  void _onSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (event) => _turn((event as PointerScrollEvent).scrollDelta.dy),
      );
    }
  }

  void _turn(double by) {
    _turned = by.sign == _turned.sign ? _turned + by : by;
    if (_turned.abs() >= wheelNotch) {
      widget.onStep!(_turned.sign.toInt());
      _turned = 0;
    }
  }

  @override
  Widget build(BuildContext context) => widget.onStep == null || Hands.of(context) == null
      ? widget.child
      : Listener(
          onPointerSignal: _onSignal,
          child: MetaData(metaData: this, child: widget.child),
        );
}
