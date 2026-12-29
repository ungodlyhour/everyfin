import 'package:flutter/widgets.dart';

import '../platform/platform.dart';
import 'edges.dart';
import 'room.dart';
import 'room_text.dart';

/// Which way a page can use both sides. Everything else takes one, including the corner and the strip at its foot.
enum FoldUse { one, book, table, player, menu }

class FoldPage extends StatelessWidget {
  const FoldPage({super.key, this.use = FoldUse.one, required this.child});

  final FoldUse use;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fold = Fold.of(context);
    final size = MediaQuery.sizeOf(context);
    final hinge = fold.hinge;
    final spine = use == FoldUse.book ? fold.spine(size) : null;
    final second = use == FoldUse.menu;
    final padding = switch (hinge) {
      null => EdgeInsets.zero,
      _ when use == FoldUse.player && (fold.posture == Posture.book || fold.across != null) => EdgeInsets.zero,
      _ when spine != null || fold.across != null && use == FoldUse.table => EdgeInsets.zero,
      _ when fold.across != null =>
        second ? EdgeInsets.only(top: hinge.bottom) : EdgeInsets.only(bottom: size.height - hinge.top),
      _ => second ? EdgeInsets.only(left: hinge.right) : EdgeInsets.only(right: size.width - hinge.left),
    };
    return _Posture(
      fold: fold,
      child: Pane(padding: padding, spine: spine, child: child),
    );
  }

  /// Before the page was confined to one pane. A menu always goes to the opposite side of a dividing fold.
  static Fold foldOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Posture>()?.fold ?? Fold.closed;

  /// Overlays are laid out in the coordinates of the whole screen, outside the smaller pane.
  static Rect? acrossOf(BuildContext context) => foldOf(context).across;
}

class _Posture extends InheritedWidget {
  const _Posture({required this.fold, required super.child});
  final Fold fold;

  @override
  bool updateShouldNotify(_Posture oldWidget) =>
      fold.posture != oldWidget.fold.posture || fold.hinge != oldWidget.fold.hinge;
}

/// The same tree even with the phone shut. The page, its focus and any picture the player is drawing stay mounted.
/// With a [spine], the page sizes its cards and texts for one column.
class Pane extends StatelessWidget {
  const Pane({super.key, required this.padding, this.spine, required this.child});

  final EdgeInsets padding;
  final Rect? spine;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final gestures = media.systemGestureInsets;
    final size = padding.deflateSize(media.size);
    final whole = padding == EdgeInsets.zero;
    final bars = _barsIn(context);
    // One of two facing pages may be without that side. The way back stands there all the same.
    final hasUprightBars = Room.of(context).hasUprightBars && (bars != null || Fold.spineOf(context) != null);
    final room = whole && spine == null
        ? Room.of(context)
        : Room.on(Size(spine?.left ?? size.width, size.height), hasUprightBars: hasUprightBars);
    final data = whole && spine == null
        ? media
        : media
              .removeDisplayFeatures(padding.deflateRect(Offset.zero & media.size))
              .copyWith(
                size: size,
                systemGestureInsets: (gestures - padding).clamp(EdgeInsets.zero, gestures) as EdgeInsets,
                textScaler: RoomText.scaler(room, growth: RoomText.growthOf(context)),
              );
    return Padding(
      padding: padding,
      child: ClipRect(
        clipBehavior: whole ? Clip.none : Clip.hardEdge,
        child: MediaQuery(
          data: data,
          child: BarSide(
            bars: bars,
            child: RoomScope(room: room, spine: spine, child: child),
          ),
        ),
      ),
    );
  }

  UprightBars? _barsIn(BuildContext context) {
    final bars = BarSide.of(context);
    final isPastThem = bars != null && (bars.isLeft ? padding.left : padding.right) > 0;
    return isPastThem ? null : BarSide.below(bars, padding.top);
  }
}

/// A heading and its list get a side each, with their own margins, clipping and scroll positions.
class FacingPages extends StatelessWidget {
  const FacingPages({super.key, required this.spine, required this.first, required this.second});

  final Rect spine;
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Pane(
        padding: EdgeInsets.only(right: MediaQuery.widthOf(context) - spine.left),
        child: first,
      ),
      Pane(
        padding: EdgeInsets.only(left: spine.right),
        child: second,
      ),
    ],
  );
}

/// Keeps the selected page when its list comes and goes. Only builds the list when there is a place for it.
class BesideList<T> extends StatefulWidget {
  const BesideList({super.key, required this.initial, required this.list, required this.page});

  final T initial;
  final Widget Function(FocusNode node, ValueChanged<T> select) list;
  final Widget Function(T selection) page;

  @override
  State<BesideList<T>> createState() => _BesideListState<T>();
}

class _BesideListState<T> extends State<BesideList<T>> {
  final _node = FocusNode();
  late T _selection = widget.initial;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spine = Fold.spineOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Pane(
          padding: EdgeInsets.only(left: spine?.right ?? 0),
          child: KeyedSubtree(key: ValueKey(_selection), child: widget.page(_selection)),
        ),
        if (spine != null)
          Pane(
            padding: EdgeInsets.only(right: MediaQuery.widthOf(context) - spine.left),
            child: Padding(
              padding: EdgeInsets.only(top: Room.of(context).titleTop),
              child: widget.list(_node, (next) => setState(() => _selection = next)),
            ),
          ),
      ],
    );
  }
}
