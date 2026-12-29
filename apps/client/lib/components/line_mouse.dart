import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../constants.dart';
import '../input/front_screen.dart';
import '../input/hands.dart';
import '../input/reach.dart';
import '../scope.dart';
import '../theme.dart';
import 'finger_hold.dart';
import 'fold_page.dart';

/// Where on a line a mouse is, from 0 to 1. A hand cannot tell apart what is nearer than [reach]. See [LineHold.scale].
typedef LineSpot = ({double share, double reach, double scale});

/// What stands above a line, at [share] of it.
typedef LineHint = ({double share, Widget child});

/// Lets a mouse go along a line from a beginning to an end. Pointing says what is there. A press or a drag takes hold of
/// it, and only letting go means it: Escape leaves everything as it was. With a [finest] step, a drag gets the more exact
/// the farther it is above or below the line.
class LineMouse extends StatefulWidget {
  const LineMouse({
    super.key,
    required this.describe,
    required this.onHold,
    required this.onDrop,
    required this.onCancel,
    this.onPoint,
    this.finest,
    this.isHeld,
    required this.child,
  });

  /// What is there. Only this is built while the mouse goes along the line.
  final LineHint Function(BuildContext context, LineSpot spot) describe;

  /// With a press, and for each move until it is let go.
  final ValueChanged<LineSpot> onHold;
  final VoidCallback onDrop;
  final VoidCallback onCancel;

  /// Whether something of its own is above the line now, or no longer. A line that goes away says so right after that.
  final ValueChanged<bool>? onPoint;

  /// See [LineHold.finest]. Null for a line on which nobody needs that.
  final double? finest;

  /// Whether what was taken hold of still is. Something else than the hand may have ended that, such as Back.
  final bool Function()? isHeld;

  /// The line, from side to side.
  final Widget child;

  @override
  State<LineMouse> createState() => _LineMouseState();
}

class _LineMouseState extends State<LineMouse> with SingleTickerProviderStateMixin {
  /// In units of the page.
  static const _reach = 4.0;

  final _hint = OverlayPortalController();
  final _spot = ValueNotifier<LineSpot?>(null);
  Hands? _hands;
  void Function()? _stop;

  /// The one that is down.
  int? _held;
  LineHold? _hold;

  /// Running while the mark glides back under the hand, and how far from it that began.
  late final Ticker _glide;
  double _gap = 0;
  double _gapLeft = 0;
  bool _isOver = false;
  bool _isPointed = false;

  bool get _hasLost => !(widget.isHeld?.call() ?? true);

  @override
  void initState() {
    super.initState();
    _glide = createTicker(_onFrame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hands == null) {
      _hands = Hands.of(context);
      _stop = _hands?.inUse.listen((hand) => hand == Hand.mouse || _held != null ? null : _point(null));
    }
  }

  @override
  void dispose() {
    _stop?.call();
    if (_isPointed) {
      final onPoint = widget.onPoint;
      // Not while the page is being built, and before the mouse comes to a line that takes the place of this one.
      WidgetsBinding.instance.addPostFrameCallback((_) => onPoint?.call(false));
    }
    if (_held != null) {
      // The mouse still tells of what it does with the button that went down here.
      _held = null;
      FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
      final onCancel = widget.onCancel;
      // Not while the page is being built.
      WidgetsBinding.instance.addPostFrameCallback((_) => onCancel());
    }
    _glide.dispose();
    _spot.dispose();
    super.dispose();
  }

  /// How far [place] is from where the line begins.
  double _alongOf(Offset place) =>
      Directionality.of(context) == TextDirection.ltr ? place.dx : context.size!.width - place.dx;

  LineSpot _spotAt(Offset place) {
    final width = context.size!.width;
    return (share: (_alongOf(place) / width).clamp(0.0, 1.0), reach: _reach / width, scale: 1);
  }

  void _point(LineSpot? spot) {
    final isShown = spot != null;
    _spot.value = spot ?? _spot.value;
    if (isShown != _isPointed) {
      _isPointed = isShown;
      isShown ? _hint.show() : _hint.hide();
      widget.onPoint?.call(isShown);
    }
  }

  void _onDown(PointerDownEvent event) {
    // It can also be the second half of a double click that brought the line here.
    final isLeftOver = FrontScreen.notePress(context, at: event.position, isTyping: false);
    if (_held != null || isLeftOver || event.buttons & kPrimaryButton == 0) {
      return;
    }

    _held = event.pointer;
    _hold = LineHold(
      finest: widget.finest,
      zone: ServicesScope.of(context).platform.isPointedAt ? pointerLineZone : lineZone,
    );
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    _follow(event.localPosition);
  }

  void _follow(Offset place) {
    final line = context.findRenderObject()! as RenderBox;
    final middle = line.size.height / 2;
    final hasReturned = _hold!.moveTo(
      _alongOf(place),
      off: place.dy - middle,
      width: line.size.width,
      room: middle - line.globalToLocal(Offset.zero).dy,
    );
    if (hasReturned) {
      _gap = _spot.value!.share - _hold!.share;
      _gapLeft = 1;
      _glide
        ..stop()
        ..start();
    }
    _take();
  }

  void _onFrame(Duration elapsed) {
    if (_hasLost) {
      return _cancel();
    }

    _gapLeft = max(0, 1 - elapsed.inMicroseconds / markGlide.inMicroseconds);
    if (_gapLeft == 0) {
      _glide.stop();
    }
    _take();
  }

  /// Takes the mark to where the hand has it, or on the way there. What it only passes then does not hold it up.
  void _take() {
    final LineHold(:share, :scale) = _hold!;
    final spot = (
      share: share + _gap * _gapLeft * _gapLeft,
      reach: _glide.isActive ? 0.0 : _reach / context.size!.width * scale,
      scale: scale,
    );
    _point(spot);
    widget.onHold(spot);
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer == _held) {
      _hasLost ? _cancel() : _follow(event.localPosition);
    }
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _held) {
      return;
    }

    if (_hasLost) {
      return _cancel();
    }

    if (_glide.isActive) {
      _glide.stop();
      _gapLeft = 0;
      _take();
    }
    _letGo();
    widget.onDrop();
  }

  void _cancel() {
    if (_held != null) {
      _letGo();
      widget.onCancel();
    }
  }

  void _letGo() {
    _held = null;
    _gapLeft = 0;
    _glide.stop();
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    if (!_isOver) {
      _point(null);
    }
  }

  /// Before anything else, which would leave full screen or the page.
  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }

    _cancel();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (_hands == null) {
      // Across the room, the pointer of a remote only presses.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapUp: (tap) {
          widget.onHold(_spotAt(tap.localPosition));
          widget.onDrop();
        },
        child: widget.child,
      );
    }

    return Reachable(
      hands: _hands!,
      isWide: true,
      isLine: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (event) {
          _isOver = true;
          // It can also come under a pointer that nobody sees.
          if (_hands!.hasMouse && _held == null) {
            _point(_spotAt(event.localPosition));
          }
        },
        onHover: (event) => event.delta == Offset.zero ? null : _point(_spotAt(event.localPosition)),
        onExit: (_) {
          _isOver = false;
          if (_held == null) {
            _point(null);
          }
        },
        child: FingerKept(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: (event) => event.pointer == _held ? _cancel() : null,
            child: OverlayPortal.overlayChildLayoutBuilder(
              controller: _hint,
              overlayChildBuilder: _buildHint,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }

  /// Over everything else on the page.
  Widget _buildHint(BuildContext context, OverlayChildLayoutInfo line) {
    final place = MatrixUtils.transformPoint(line.childPaintTransform, Offset.zero) & line.childSize;
    final across = FoldPage.acrossOf(context);
    final above = across != null && place.center.dy >= across.bottom ? across.bottom : 0.0;
    final isMirrored = Directionality.of(context) == TextDirection.rtl;
    return IgnorePointer(
      child: ValueListenableBuilder(
        valueListenable: _spot,
        builder: (context, spot, _) {
          final (:share, :child) = widget.describe(context, spot!);
          return CustomSingleChildLayout(
            delegate: _AboveLine(line: place, above: above, share: isMirrored ? 1 - share : share),
            child: child,
          );
        },
      ),
    );
  }
}

/// What there is at a place on a line, in words.
class LineLabel extends StatelessWidget {
  const LineLabel(this.text, {super.key, this.sign, this.name});

  final String text;

  /// See [SignedTime].
  final String? sign;
  final String? name;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(maxWidth: 520),
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(color: Palette.surfaceRaised, borderRadius: BorderRadius.circular(Sizes.radius)),
    child: switch (sign) {
      final String sign => SignedTime(text, sign: sign, name: name, style: TextStyles.label),
      null => Text([text, ?name].join('   '), style: TextStyles.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    },
  );
}

/// A time on a line, beside it how the hand moves the mark there, and then what is there.
class SignedTime extends StatelessWidget {
  const SignedTime(this.time, {super.key, required this.sign, this.name, required this.style, this.nameStyle});

  final String time;
  final String sign;
  final String? name;
  final TextStyle style;
  final TextStyle? nameStyle;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: time,
      style: style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      children: [
        TextSpan(
          text: '  $sign',
          style: const TextStyle(color: Palette.accent, fontWeight: FontWeight.w700),
        ),
        if (name case final String name) TextSpan(text: '   $name', style: nameStyle),
      ],
    ),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );
}

/// Puts something above a place on a line, but never past its ends.
class _AboveLine extends SingleChildLayoutDelegate {
  const _AboveLine({required this.line, required this.above, required this.share});

  final double above;

  static const _gap = 10.0;

  final Rect line;

  /// From the left.
  final double share;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: line.width, maxHeight: above == 0 ? line.top : max(0, line.top - above - _gap));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final farthest = line.right - childSize.width;
    final left = line.left + line.width * share - childSize.width / 2;
    return Offset(
      farthest < line.left ? line.left : left.clamp(line.left, farthest),
      max(above, line.top - _gap - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_AboveLine old) => old.line != line || old.share != share || old.above != above;
}
