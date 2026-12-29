import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/edges.dart';
import '../../components/hand_button.dart';
import '../../components/motion.dart';
import '../../components/observe.dart';
import '../../constants.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../../theme.dart';
import 'device_panel.dart';

/// How it is with the other device that everything goes to.
enum CastPhase {
  /// None is chosen.
  idle,

  /// It is on its way.
  connecting,
  connected;

  static CastPhase of(RemoteDevices devices) => switch (null) {
    _ when devices.coming.value != null => connecting,
    _ when devices.current.value != null => connected,
    _ => idle,
  };
}

/// What somebody hears who is on the button.
String describeCastButton(RemoteDevices devices) => switch (CastPhase.of(devices)) {
  CastPhase.idle => t('cast_to'),
  CastPhase.connecting => t('cast_connecting', {'name': devices.coming.value!.device.name}),
  CastPhase.connected => t('cast_on', {'name': devices.current.value!.name}),
};

/// The button for a page that has no corner, see [ScreenCorner]. [onPress] is for one that has something to do before the
/// list opens.
class CastButton extends StatelessWidget {
  const CastButton({super.key, this.onPress, this.size = fingerRoom});

  final VoidCallback? onPress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Session(:devices) = SessionScope.of(context);
    return ObserveAll(
      [devices.current, devices.coming],
      builder: (context) => HandButton(
        label: describeCastButton(devices),
        size: BarSide.holds(context) ? BarSide.button : size,
        ground: BarSide.holds(context) ? BarSide.ground : Palette.clear,
        onPress: onPress ?? () => unawaited(openDevices(context)),
        child: const CastSign(),
      ),
    );
  }
}

/// The same as one of several over a video.
HandTool castTool({required VoidCallback onPress}) =>
    HandTool(icon: AppIcons.cast, label: t('cast_to'), sign: const CastSign(), onPress: onPress);

/// The sign that everybody knows for this. It moves for as long as a device is on its way, and is filled once it is there.
class CastSign extends StatefulWidget {
  const CastSign({super.key, this.color});

  static const size = 26.0;

  /// By how it is with the device, unless there is only one that can be read on what is behind it.
  final Color? color;

  @override
  State<CastSign> createState() => _CastSignState();
}

class _CastSignState extends State<CastSign> with SingleTickerProviderStateMixin {
  static const _round = Duration(milliseconds: 1400);

  late final RemoteDevices _devices = SessionScope.of(context).devices;
  late final _waves = AnimationController(vsync: this, duration: _round);
  late final List<void Function()> _stops;

  @override
  void initState() {
    super.initState();
    _stops = [_devices.current.listen((_) => setState(_move)), _devices.coming.listen((_) => setState(_move))];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _waves.dispose();
    super.dispose();
  }

  /// For whoever wants less movement on this device.
  bool get _isStill => wantsLessMotion(context) || MediaQuery.disableAnimationsOf(context);

  void _move() {
    final isMoving = CastPhase.of(_devices) == CastPhase.connecting && !_isStill;
    if (isMoving && !_waves.isAnimating) {
      unawaited(_waves.repeat());
    } else if (!isMoving) {
      _waves.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = CastPhase.of(_devices);
    return RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(CastSign.size),
        painter: _CastPainter(
          phase: phase,
          color: widget.color ?? (phase == CastPhase.connected ? Palette.accent : Palette.text),
          waves: _waves,
        ),
      ),
    );
  }
}

/// A screen with waves in its corner, drawn on 24 by 24 as the icon of the same name is.
class _CastPainter extends CustomPainter {
  _CastPainter({required this.phase, required this.color, required this.waves}) : super(repaint: waves);

  static const _side = 24.0;

  /// Of a wave that has not been reached yet.
  static const _faint = 0.3;

  static final _frame = Path()
    ..moveTo(21, 3)
    ..lineTo(3, 3)
    ..arcToPoint(const Offset(1, 5), radius: const Radius.circular(2), clockwise: false)
    ..lineTo(1, 8)
    ..lineTo(3, 8)
    ..lineTo(3, 5)
    ..lineTo(21, 5)
    ..lineTo(21, 19)
    ..lineTo(14, 19)
    ..lineTo(14, 21)
    ..lineTo(21, 21)
    ..arcToPoint(const Offset(23, 19), radius: const Radius.circular(2), clockwise: false)
    ..lineTo(23, 5)
    ..arcToPoint(const Offset(21, 3), radius: const Radius.circular(2), clockwise: false)
    ..close();

  static final _picture = Path()
    ..moveTo(19, 7)
    ..lineTo(5, 7)
    ..lineTo(5, 8.63)
    ..arcToPoint(const Offset(13.37, 17), radius: const Radius.circular(13))
    ..lineTo(19, 17)
    ..close();

  /// From the corner outwards.
  static final _waves = [
    Path()
      ..moveTo(1, 18)
      ..lineTo(1, 21)
      ..lineTo(4, 21)
      ..arcToPoint(const Offset(1, 18), radius: const Radius.circular(3), clockwise: false)
      ..close(),
    for (final (near, far) in const [(5.0, 7.0), (9.0, 11.0)])
      Path()
        ..moveTo(1, 21 - far)
        ..lineTo(1, 21 - near)
        ..arcToPoint(Offset(1 + near, 21), radius: Radius.circular(near))
        ..lineTo(1 + far, 21)
        ..arcToPoint(Offset(1, 21 - far), radius: Radius.circular(far), clockwise: false)
        ..close(),
  ];

  final CastPhase phase;
  final Color color;
  final Animation<double> waves;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _side);
    final paint = Paint()..color = color;
    canvas.drawPath(_frame, paint);
    if (phase == CastPhase.connected) {
      canvas.drawPath(_picture, paint);
    }
    for (final (index, wave) in _waves.indexed) {
      canvas.drawPath(wave, phase == CastPhase.connecting ? (Paint()..color = _shadeOf(index)) : paint);
    }
  }

  /// One after the other lights up, and then all of them begin anew.
  Color _shadeOf(int index) {
    final reached = (waves.value * (_waves.length + 1) - index).clamp(0.0, 1.0);
    return color.withValues(alpha: color.a * (_faint + (1 - _faint) * reached));
  }

  @override
  bool shouldRepaint(_CastPainter old) => phase != old.phase || color != old.color;
}
