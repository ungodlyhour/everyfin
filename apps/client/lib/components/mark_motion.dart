import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';

/// Where the mark is on its line from frame to frame, from 0 to 1. While a key is held it runs, and it glides to where a
/// press puts it. For a frame only what listens to that is drawn again, and nothing is built.
class MarkMotion extends StatefulWidget {
  const MarkMotion({super.key, required this.mark, required this.span, required this.builder});

  /// Whoever has this built does it again when the mark moves, or what plays.
  final LineMark mark;
  final TimelineSpan span;
  final Widget Function(BuildContext context, ValueListenable<double> share) builder;

  @override
  State<MarkMotion> createState() => _MarkMotionState();
}

class _MarkMotionState extends State<MarkMotion> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onFrame);
  late final _share = ValueNotifier(_goal);
  late Duration? _target = widget.mark.target.value;
  bool _hasRun = false;

  /// How far from where it belongs it was when it began to glide there.
  double _gap = 0;

  double get _goal => widget.span.shareOf(widget.mark.target.value ?? widget.mark.position);

  @override
  void didUpdateWidget(MarkMotion old) {
    super.didUpdateWidget(old);
    final LineMark(:target, :running, :isHeld) = widget.mark;
    if (running != null) {
      _ticker.isActive ? null : _ticker.start();
      _hasRun = true;
    } else if ((_hasRun || target.value != _target) && target.value != null && !isHeld) {
      _hasRun = false;
      _gap = _share.value - _goal;
      _ticker
        ..stop()
        ..start();
    } else if (!_ticker.isActive || target.value == null || isHeld) {
      _hasRun = false;
      _ticker.stop();
      _share.value = _goal;
    }
    _target = target.value;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _share.dispose();
    super.dispose();
  }

  void _onFrame(Duration elapsed) {
    if (widget.mark.running case final Duration running) {
      _share.value = widget.span.shareOf(running);
      return;
    }

    // The run is over, and what comes of it is built in this frame.
    if (_hasRun) {
      return;
    }

    final left = 1 - elapsed.inMicroseconds / markGlide.inMicroseconds;
    _share.value = _goal + (left > 0 ? _gap * left * left : 0);
    if (left <= 0) {
      _ticker.stop();
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _share);
}

/// Puts what belongs to a mark above it, but never past the ends of the line. All of that is there already, so nothing is
/// built or measured while the mark moves.
class AboveMark extends StatelessWidget {
  const AboveMark({super.key, required this.share, required this.width, required this.child});

  final ValueListenable<double> share;

  /// Of the [child].
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flow(
    clipBehavior: Clip.none,
    delegate: _AboveMark(share),
    children: [SizedBox(width: width, child: child)],
  );
}

class _AboveMark extends FlowDelegate {
  _AboveMark(this.share) : super(repaint: share);

  final ValueListenable<double> share;

  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, 0);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final width = context.size.width;
    final own = context.getChildSize(0)!;
    final left = (share.value * width - own.width / 2).clamp(0.0, max(0.0, width - own.width)).toDouble();
    context.paintChild(0, transform: Matrix4.translationValues(left, -own.height, 0));
  }

  @override
  bool shouldRepaint(_AboveMark old) => old.share != share;
}
