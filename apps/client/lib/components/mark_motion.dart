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
  const AboveMark({
    super.key,
    required this.share,
    required this.width,
    this.beside,
    this.beyond = (before: 0, after: 0),
    required this.child,
  });

  final ValueListenable<double> share;

  /// Of the [child].
  final double width;

  /// What stands on both sides of the [child].
  final ({Widget before, Widget after})? beside;

  /// How far those may reach past the ends of the line.
  final ({double before, double after}) beyond;
  final Widget child;

  @override
  Widget build(BuildContext context) => Flow(
    clipBehavior: Clip.none,
    delegate: _AboveMark(share, beyond),
    children: [
      SizedBox(width: width, child: child),
      if (beside case (:final before, :final after)?) ...[before, after],
    ],
  );
}

class _AboveMark extends FlowDelegate {
  _AboveMark(this.share, this.beyond) : super(repaint: share);

  static const _gap = 10.0;

  final ValueListenable<double> share;
  final ({double before, double after}) beyond;

  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, 0);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => const BoxConstraints();

  @override
  void paintChildren(FlowPaintingContext context) {
    final width = context.size.width;
    final own = context.getChildSize(0)!;
    double hold(double left, double least, double most) => min(max(left, least), max(least, most));
    void paint(int child, double left) =>
        context.paintChild(child, transform: Matrix4.translationValues(left, -context.getChildSize(child)!.height, 0));
    final left = hold(share.value * width - own.width / 2, 0, width - own.width);
    if (context.childCount == 1) {
      return paint(0, left);
    }

    final (before, after) = (context.getChildSize(1)!.width + _gap, context.getChildSize(2)!.width + _gap);
    final middle = hold(left, before - beyond.before, width + beyond.after - after - own.width);
    paint(0, middle);
    paint(1, middle - before);
    paint(2, middle + own.width + _gap);
  }

  @override
  bool shouldRepaint(_AboveMark old) => old.share != share || old.beyond != beyond;
}
