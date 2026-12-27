import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../app_icon.dart';
import '../constants.dart';

/// Says that something takes its time: the fins of the app's icon, which light up one after the other. Appears only when
/// the wait is long enough to wonder about.
class Spinner extends StatefulWidget {
  const Spinner({super.key, this.size = 48, this.color, this.meanwhile});

  final double size;

  /// Instead of the colours that the fins have of their own, for a ground that does not go with those.
  final Color? color;

  /// What stands there until it appears.
  final Widget? meanwhile;

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final _light = AnimationController(vsync: this, duration: FinsPainter.round);
  late final Timer _untilDue;
  bool _isDue = false;

  @override
  void initState() {
    super.initState();
    _untilDue = Timer(spinnerDelay, () {
      setState(() => _isDue = true);
      _light.repeat();
    });
  }

  @override
  void dispose() {
    _untilDue.cancel();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: _isDue
        ? RepaintBoundary(
            child: CustomPaint(painter: FinsPainter(_light, color: widget.color)),
          )
        : widget.meanwhile,
  );
}

/// The fins as the front wave of the icon leaves them, the largest first.
final _fins = [
  for (final (fin, _) in appIconParts.take(3)) Path.combine(PathOperation.difference, fin, appIconParts[3].$1),
];
final _bounds = _fins.first.getBounds();

class FinsPainter extends CustomPainter {
  FinsPainter(this.light, {this.color}) : super(repaint: light);

  /// How long the light takes to come round.
  static const round = Duration(milliseconds: 1800);

  /// What part of a round lies between one fin and the next. The smallest begins.
  static const _step = 0.14;

  static const _unlit = Color(0xFF26262E);

  /// Each fin as it is, and with the light on it. The largest is brighter than in the icon, where it has a sky behind it.
  static final _own = [
    _roundOf(const Color(0xFF8A45B5), _unlit, const Color(0xFFB45FE0)),
    _roundOf(const Color(0xFFD8486B), _unlit, const Color(0xFFFF7A98)),
    _roundOf(const Color(0xFFFFE0A0), _unlit, const Color(0xFFFFF3D6)),
  ];

  /// With one colour for all, how much there is of it tells them apart.
  static final _strength = [
    _roundOf(const Color(0x4D000000), const Color(0x1A000000), const Color(0x80000000)),
    _roundOf(const Color(0x73000000), const Color(0x1A000000), const Color(0x99000000)),
    _roundOf(const Color(0xFF000000), const Color(0x1A000000), const Color(0xFF000000)),
  ];

  static Animatable<Color?> _roundOf(Color plain, Color unlit, Color lit) => TweenSequence([
    for (final (from, to, weight) in [(plain, unlit, 22.0), (unlit, lit, 26.0), (lit, plain, 52.0)])
      TweenSequenceItem(
        tween: ColorTween(begin: from, end: to).chain(CurveTween(curve: Curves.easeInOut)),
        weight: weight,
      ),
  ]);

  final Animation<double> light;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(size.width / _bounds.width, size.height / _bounds.height);
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..translate(-_bounds.center.dx, -_bounds.center.dy);
    for (final (index, fin) in _fins.indexed) {
      canvas.drawPath(fin, Paint()..color = _colourOf(index));
    }
  }

  Color _colourOf(int index) {
    final place = (light.value - (_fins.length - 1 - index) * _step) % 1;
    final one = color;
    return one == null
        ? _own[index].transform(place)!
        : one.withValues(alpha: one.a * _strength[index].transform(place)!.a);
  }

  @override
  bool shouldRepaint(FinsPainter old) => light != old.light || color != old.color;
}
