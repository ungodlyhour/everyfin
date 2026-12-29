import 'dart:math';
import 'dart:ui' show DisplayFeature;

import 'package:flutter/widgets.dart';

import '../constants.dart';
import '../platform/platform.dart';
import '../theme.dart';
import 'room.dart';

/// Where the buttons of the window lie in front of the app, in units of the canvas. Null while there are none, as on
/// every TV and on a computer.
class WindowButtons extends InheritedWidget {
  const WindowButtons({super.key, required this.place, required super.child});

  final Rect? place;

  static Rect? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WindowButtons>()?.place;

  @override
  bool updateShouldNotify(WindowButtons old) => place != old.place;
}

/// Where the buttons of a page stand one below the other instead of in a line above it, in units of the canvas. Null almost
/// everywhere, see [UprightBars]. Whoever puts something there [leaves] the rest to what is in the page.
class BarSide extends InheritedWidget {
  const BarSide({super.key, required this.bars, required super.child});

  /// Of a button there.
  static const button = 48.0;
  static const gap = 12.0;

  /// Beside it at the edge of the screen, in points of that.
  static const _leastMargin = 12.0;

  /// Of whatever stands there, because rows of the page run through behind it.
  static const ground = Color(0xE6232A38);

  final UprightBars? bars;

  static UprightBars? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BarSide>()?.bars;

  /// How many points of the screen a unit can take before a button is too large for it.
  static double fit(UprightBars bars) => 2 * (bars.middle - _leastMargin) / button;

  /// What is left of it below something of that [height].
  static UprightBars leave(UprightBars bars, {double height = button}) =>
      (isLeft: bars.isLeft, middle: bars.middle, top: bars.top + height + gap, bottom: bars.bottom);

  /// The same, but no part of it above [top].
  static UprightBars from(UprightBars bars, double top) =>
      (isLeft: bars.isLeft, middle: bars.middle, top: max(bars.top, top), bottom: bars.bottom);

  /// The same for what begins that much further down the screen.
  static UprightBars? below(UprightBars? bars, double height) => bars == null
      ? null
      : (isLeft: bars.isLeft, middle: bars.middle, top: bars.top - height, bottom: bars.bottom - height);

  /// Goes into a [Stack] that reaches that side of the screen.
  static Widget place(UprightBars bars, {required Widget child}) => Positioned(
    top: bars.top,
    left: bars.isLeft ? bars.middle - button / 2 : null,
    right: bars.isLeft ? null : bars.middle - button / 2,
    child: _Standing(child: child),
  );

  /// The same for several, one below the other.
  static Widget placeAll(UprightBars bars, List<Widget> buttons) => place(
    bars,
    child: Column(spacing: gap, children: buttons),
  );

  /// Whether this is something that stands there.
  static bool holds(BuildContext context) => context.getInheritedWidgetOfExactType<_Standing>() != null;

  @override
  bool updateShouldNotify(BarSide old) => bars != old.bars;
}

class _Standing extends InheritedWidget {
  const _Standing({required super.child});

  @override
  bool updateShouldNotify(_Standing old) => false;
}

/// Keeps a page clear of what the system has in front of it: a notch, a bar, the buttons of the window. Inside, the page
/// takes what is left for the whole screen. A page that fills the screen asks [of] what to keep free of words and
/// buttons, and [MediaQuery.viewInsets] how much of it the keyboard of the system hides.
class WithinEdges extends StatelessWidget {
  const WithinEdges({super.key, this.reachesStart = true, required this.child}) : _isBelow = false;

  /// Only below what is at the top. Rows and lists reach the other edges, so the page itself keeps the sides free with
  /// [Room.marginsOf], and ends its lists above the lower edge with [lowerOf]. What it has behind everything else still
  /// goes up to the top with [BehindEdges].
  const WithinEdges.below({super.key, required this.child}) : reachesStart = true, _isBelow = true;

  /// Whether it goes all across the screen. A panel at its end does not, and need not care what is at its start.
  final bool reachesStart;
  final bool _isBelow;
  final Widget child;

  /// How much there is at the foot of the screen that a list goes on under and ends above, in units of the canvas.
  static double lowerOf(BuildContext context) => MediaQuery.viewPaddingOf(context).bottom;

  /// The three buttons that Android can have there are higher than this, in its own units, and nothing dims what is behind
  /// them. A line to swipe on is lower, and a page may be seen there.
  static const _systemButtons = 40.0;

  static bool hasButtonsOf(BuildContext context) {
    final view = View.of(context);
    return view.viewPadding.bottom / view.devicePixelRatio > _systemButtons;
  }

  /// What the system has on each side, in units of the canvas. The buttons of the window count for the top.
  static EdgeInsetsDirectional of(BuildContext context) {
    final sides = MediaQuery.viewPaddingOf(context);
    final (start, end) = switch (Directionality.of(context)) {
      TextDirection.ltr => (sides.left, sides.right),
      TextDirection.rtl => (sides.right, sides.left),
    };
    return EdgeInsetsDirectional.fromSTEB(
      start,
      max(sides.top, WindowButtons.of(context)?.bottom ?? 0),
      end,
      sides.bottom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final all = of(context).copyWith(start: reachesStart ? null : 0);
    final edges = _isBelow ? EdgeInsetsDirectional.only(top: all.top) : all;
    final left = _isBelow ? media.viewPadding.copyWith(top: 0) : EdgeInsets.zero;
    return CustomPaint(
      painter: _isBelow && edges.top > 0 ? _TopPainter(edges.top) : null,
      child: Padding(
        padding: edges,
        child: MediaQuery(
          data: media.copyWith(
            size: edges.deflateSize(media.size),
            displayFeatures: [
              for (final DisplayFeature(:bounds, :type, :state) in media.displayFeatures)
                DisplayFeature(
                  bounds: bounds.translate(-edges.resolve(Directionality.of(context)).left, -edges.top),
                  type: type,
                  state: state,
                ),
            ],
            padding: left,
            viewPadding: left,
            viewInsets: media.viewInsets.copyWith(bottom: max(0, media.viewInsets.bottom - edges.bottom)),
          ),
          child: _Above(
            height: edges.top,
            child: WindowButtons(
              place: null,
              child: BarSide(bars: _isBelow ? BarSide.below(BarSide.of(context), edges.top) : null, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nothing else of a page is up there. Without it one could see the page before, or nothing at all.
class _TopPainter extends CustomPainter {
  const _TopPainter(this.height);

  final double height;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & Size(size.width, height), Paint()..color = Palette.background);

  @override
  bool shouldRepaint(_TopPainter old) => height != old.height;
}

/// How much [WithinEdges] keeps free above what is in it.
class _Above extends InheritedWidget {
  const _Above({required this.height, required super.child});

  final double height;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Above>()?.height ?? 0;

  @override
  bool updateShouldNotify(_Above old) => height != old.height;
}

/// Fills the room it is given, and what is above that up to the top of the screen, for the picture behind a page.
class BehindEdges extends StatelessWidget {
  const BehindEdges({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(delegate: _UpToTop(_Above.of(context)), child: child);
}

class _UpToTop extends SingleChildLayoutDelegate {
  const _UpToTop(this.above);

  final double above;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(constraints.biggest + Offset(0, above));

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(0, -above);

  @override
  bool shouldRelayout(_UpToTop old) => above != old.above;
}

/// Has a page keep that much more free at its edges than the system wants, for something of the app that stands there.
class MoreEdges extends StatelessWidget {
  const MoreEdges({super.key, required this.more, required this.child});

  final EdgeInsetsDirectional more;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final more = this.more.resolve(Directionality.of(context));
    return MediaQuery(
      data: media.copyWith(padding: media.padding + more, viewPadding: media.viewPadding + more),
      child: child,
    );
  }
}

/// Goes into a [Stack] between a page and what stands in its place at the top while the page scrolls there. Up to the
/// top of the screen there is nothing to be seen of the page then.
class FadeUnderTop extends StatelessWidget {
  const FadeUnderTop({super.key, required this.isShown, required this.height, required this.length});

  /// Whether the page has scrolled there.
  final bool isShown;

  /// From the top of the page to where it is all there again.
  final double height;

  /// How much of that it takes to go out.
  final double length;

  @override
  Widget build(BuildContext context) => Positioned(
    top: 0,
    left: 0,
    right: 0,
    height: height,
    child: AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      duration: scrollDuration,
      child: BehindEdges(child: EdgeFade.above(length: length)),
    ),
  );
}

/// Has a list that goes on to the foot of the screen end a little above that, where nothing of the system does.
class EndsAboveFoot extends StatelessWidget {
  const EndsAboveFoot({super.key, required this.child});

  /// Lower than anything that a page goes out above, such as buttons.
  static const space = 24.0;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final sides = MediaQuery.viewPaddingOf(context);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(viewPadding: sides.copyWith(bottom: max(space, sides.bottom))),
      child: child,
    );
  }
}

/// Lets a page go out where it scrolls under something at an edge, instead of cutting it off there.
class EdgeFade extends StatelessWidget {
  const EdgeFade.above({super.key, required this.length}) : ground = Palette.background, _isAbove = true;

  const EdgeFade.below({super.key, required this.length, this.ground = Palette.background}) : _isAbove = false;

  /// Up to where the page is all gone.
  final double length;

  /// What the page stands on.
  final Color ground;
  final bool _isAbove;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, room) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: _isAbove ? Alignment.bottomCenter : Alignment.topCenter,
            end: _isAbove ? Alignment.topCenter : Alignment.bottomCenter,
            colors: [ground.withValues(alpha: 0), ground],
            stops: [0, min(1, length / room.maxHeight)],
          ),
        ),
      ),
    ),
  );
}
