import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../components/button_row.dart';
import '../../components/motion.dart';
import '../../components/pressable.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_ends.dart';
import '../../constants.dart';
import '../../input/remote.dart';
import '../../theme.dart';

/// The ring goes outside a place, without changing the size of its picture.
class LargeFocus extends StatelessWidget {
  const LargeFocus({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final small = Room.of(context).isTight;
    final radius = small ? 10.0 : 16.0;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        ClipRRect(borderRadius: BorderRadius.circular(radius), child: child),
        if (on)
          Positioned.fill(
            left: small ? -5 : -10,
            right: small ? -5 : -10,
            top: small ? -5 : -10,
            bottom: small ? -5 : -10,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Palette.focus, width: small ? 3 : 6),
                  borderRadius: BorderRadius.circular(radius + (small ? 5 : 10)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

TextStyle largeText(double size, {bool bold = true, Color color = Palette.text}) => TextStyles.title.copyWith(
  fontSize: size,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
  height: 1.16,
  color: color,
);

Widget line(String words, double size, {bool bold = true, Color color = Palette.text, int lines = 1}) => Text(
  words,
  style: largeText(size, bold: bold, color: color),
  maxLines: lines,
  overflow: TextOverflow.ellipsis,
);

const light = Color(0xFFC4CBD7);

/// Actions are one row on the TV and one per line on a phone. Library and season names can run past the end.
class LargeButtons extends StatefulWidget {
  const LargeButtons({
    super.key,
    required this.actions,
    this.tabs = false,
    this.trailing = 0,
    this.waiting = false,
    this.focusNode,
    this.autofocus = true,
    this.verticalKeys = true,
  });

  final List<RowAction> actions;
  final bool tabs;

  /// These last actions stay in place while the rest arrive or scroll.
  final int trailing;
  final bool waiting;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool verticalKeys;

  @override
  State<LargeButtons> createState() => _LargeButtonsState();
}

class _LargeButtonsState extends State<LargeButtons> {
  late int _index;
  bool _focused = false;
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  int get _trailingStart => widget.actions.length - widget.trailing;
  bool get _vertical => !widget.tabs && Room.of(context).isNarrow && !Room.of(context).isLow;

  @override
  void initState() {
    super.initState();
    _index = widget.waiting ? -1 : max(0, widget.actions.indexWhere((action) => action.isOn));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(LargeButtons old) {
    super.didUpdateWidget(old);
    // Search and Settings keep their place from the end, including through a retry.
    if (_index >= old.actions.length - old.trailing) {
      _index += widget.actions.length - old.actions.length;
    }
    _index = _index.clamp(widget.waiting ? -1 : 0, widget.actions.length - 1);
  }

  void _move(int index, {bool pointed = false}) {
    if (index == _index) return;
    setState(() => _index = index);
    if (!pointed) _show();
  }

  void _show() {
    if (_index >= _trailingStart || !_scroll.hasClients) return;
    final target = _keys[_index]?.currentContext?.findRenderObject();
    if (target != null) {
      unawaited(
        _scroll.position.ensureVisible(
          target,
          alignment: .5,
          duration: wantsLessMotion(context) || MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : scrollDuration,
        ),
      );
    }
  }

  /// Music that starts takes room from the row, and a library on its way adds to it.
  bool _onMetrics(ScrollMetricsNotification change) {
    _show();
    return false;
  }

  bool _press(RemotePress press) {
    if (press.key == RemoteKey.select) {
      if (_index < 0) _move(0);
      if (!press.isRepeat) widget.actions[_index].onSelect();
      return true;
    }
    final step = switch (press.key) {
      RemoteKey.left => -1,
      RemoteKey.right => 1,
      RemoteKey.up when _vertical && widget.verticalKeys => -1,
      RemoteKey.down when _vertical && widget.verticalKeys => 1,
      _ => 0,
    };
    if (step == 0 || _index + step < 0 || _index + step >= widget.actions.length) return false;
    _move(_index + step);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final room = Room.of(context);
    final size = room.isAmple
        ? (widget.tabs ? 28.0 : 36.0)
        : room.isTight
        ? 20.0
        : 24.0;
    final height = room.isAmple
        ? (widget.tabs ? 70.0 : 92.0)
        : room.isLow
        ? 46.0
        : 56.0;
    final gap = room.isTight
        ? 12.0
        : widget.tabs
        ? 18.0
        : 24.0;
    final buttonHeight = height * RoomText.growthOf(context).clamp(1.0, 1.3);
    return RemoteArea(
      focusNode: widget.focusNode,
      isAutofocused: widget.autofocus,
      onPress: _press,
      onFocusChange: (on) => setState(() => _focused = on),
      onTab: (press) {
        final next = press.from(_index, count: widget.actions.length);
        if (next == null) return false;
        _move(next);
        return true;
      },
      child: LayoutBuilder(
        builder: (context, bounds) {
          List<Widget> buttons(int first, int end, double width) => [
            for (var i = first; i < end; i++) _button(i, widget.actions[i], size, buttonHeight, width),
          ];
          if (_vertical)
            return Column(
              mainAxisSize: MainAxisSize.min,
              spacing: gap,
              children: buttons(0, _trailingStart, bounds.maxWidth),
            );
          final inset = widget.trailing == 0
              ? 0.0
              : room.isTight
              ? 5.0
              : 10.0;
          Widget scrolling(double width) => RowEnds(
            size: 32,
            margin: EdgeInsets.zero,
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _onMetrics,
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                clipBehavior: inset == 0 ? Clip.none : Clip.hardEdge,
                padding: EdgeInsets.all(inset),
                child: Row(spacing: gap, children: buttons(0, _trailingStart, max(1, width - 2 * inset))),
              ),
            ),
          );
          if (widget.trailing == 0) return scrolling(bounds.maxWidth);
          return SizedBox(
            height: buttonHeight + inset * 2,
            child: Row(
              spacing: gap,
              children: [
                Expanded(child: LayoutBuilder(builder: (_, space) => scrolling(space.maxWidth))),
                ...buttons(_trailingStart, widget.actions.length, bounds.maxWidth * .38),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _button(int index, RowAction action, double size, double height, double width) {
    final chosen = _focused && _index == index;
    final white = widget.tabs ? action.isOn : chosen || !_focused && index == 0;
    final color = white ? Palette.onFocus : Palette.text;
    final tight = Room.of(context).isTight;
    final compact = !widget.tabs && width < 1120;
    final font = action.isQuiet
        ? min(18.0, size)
        : compact
        ? min(30.0, size)
        : size;
    return Pressable(
      key: index >= _trailingStart ? ValueKey(index - widget.actions.length) : _keys.putIfAbsent(index, GlobalKey.new),
      onHighlight: ({required isPointed}) => _move(index, pointed: isPointed),
      onPress: action.onSelect,
      child: Semantics(
        button: true,
        selected: action.isOn,
        onTap: action.onSelect,
        focused: chosen,
        label: action.label,
        child: ExcludeSemantics(
          child: LargeFocus(
            on: chosen,
            child: Container(
              height: height,
              width: _vertical ? width : null,
              constraints: BoxConstraints(maxWidth: width),
              color: white ? Palette.focus : Palette.surfaceRaised,
              padding: EdgeInsets.symmetric(
                horizontal: tight
                    ? 14
                    : widget.tabs || compact
                    ? 22
                    : 44,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: tight ? 7 : 12,
                children: [
                  if (action.icon case final IconData icon) Icon(icon, color: color, size: font * 1.1),
                  if (!action.isIconOnly) Flexible(child: line(action.label, font, color: color)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
