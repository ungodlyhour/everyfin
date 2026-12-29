import 'dart:math';
import 'dart:ui' show clampDouble;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../input/hands.dart';
import '../theme.dart';
import 'desk_text.dart';
import 'tv_keyboard.dart';

/// Moves the pages up while a keyboard would hide what someone types into, and only as far as it takes.
/// Nothing on them is laid out anew.
class KeyboardRoom extends StatefulWidget {
  const KeyboardRoom({super.key, required this.child});

  final Widget child;

  /// Only the controller goes to these keys. The field keeps focus, including for the first real keystroke.
  static bool press(BuildContext context, KeyEvent event, {FocusNode? digitKeys}) {
    final room = context.findAncestorStateOfType<_KeyboardRoomState>();
    if (room == null || room._hands == null) {
      return false;
    }
    if (digitKeys != null) {
      return digitKeys.onKeyEvent?.call(digitKeys, event) == KeyEventResult.handled;
    }
    return room._press(event);
  }

  @override
  State<KeyboardRoom> createState() => _KeyboardRoomState();
}

class _KeyboardRoomState extends State<KeyboardRoom> {
  /// Between the text and the keyboard, for the box around the text.
  static const _gap = 28.0;

  final _pages = GlobalKey();
  final _keys = FocusNode();
  final _keyboard = GlobalKey();
  late final Hands? _hands = Hands.forGamepadKeyboard(context);
  late final void Function()? _stop;
  DeskText? _typing;
  double _shift = 0;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
    _stop = _hands?.gamepad.listen((byController) {
      if (!byController) _show(null);
    });
  }

  @override
  void dispose() {
    _stop?.call();
    _keys.dispose();
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  DeskText? get _field => DeskText.inUse?.context.findAncestorWidgetOfExactType<DeskText>();

  void _onFocus() {
    _show((_hands?.gamepad.value ?? false) ? _field : null);
  }

  void _show(DeskText? field) {
    final line = (field?.isUnseen ?? false) ? null : field;
    if (_typing != line) {
      setState(() => _typing = line);
    }
    _measureLater();
  }

  bool _press(KeyEvent event) {
    if (_typing == null) {
      if (event.logicalKey != LogicalKeyboardKey.select || _field == null) {
        return false;
      }
      _show(_field);
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.goBack) {
      _show(null);
      return true;
    }
    return _keys.onKeyEvent?.call(_keys, event) == KeyEventResult.handled;
  }

  /// Use the same selection, formatters and change notifications as typing into the field.
  void _type(String text) {
    final field = DeskText.inUse;
    if (field == null || field.widget.controller != _typing?.controller) {
      return;
    }
    final value = field.textEditingValue;
    final selection = value.selection;
    final start = text.isEmpty && selection.isCollapsed
        ? selection.textBefore(value.text).characters.skipLast(1).string.length
        : selection.start;
    field.userUpdateTextEditingValue(
      value
          .replaced(TextRange(start: start, end: selection.end), text)
          .copyWith(selection: TextSelection.collapsed(offset: start + text.length)),
      SelectionChangedCause.keyboard,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.viewInsetsOf(context);
    _measureLater();
  }

  void _measureLater() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _measure() : null);

  void _measure() {
    final shift = _findShift();
    if (shift != _shift) {
      setState(() => _shift = shift);
    }
  }

  double _findShift() {
    final keyboard = _keyboard.currentContext?.size?.height ?? MediaQuery.viewInsetsOf(context).bottom;
    final field = keyboard > 0 ? DeskText.inUse?.context : null;
    final text = field?.findRenderObject() as RenderBox?;
    if (text == null || _typing == null && field?.findAncestorWidgetOfExactType<AboveKeyboard>() != null) {
      return 0;
    }

    final pages = _pages.currentContext!.findRenderObject()! as RenderBox;
    final end = text.localToGlobal(text.size.bottomLeft(Offset.zero), ancestor: pages).dy + _gap;
    return clampDouble(end - (pages.size.height - keyboard), 0, keyboard);
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Transform.translate(
        offset: Offset(0, -_shift),
        child: KeyedSubtree(key: _pages, child: widget.child),
      ),
      if (_typing case final line?) _buildKeys(line),
    ],
  );

  Widget _buildKeys(DeskText line) => Positioned(
    bottom: 0,
    left: 0,
    right: 0,
    child: Container(
      key: _keyboard,
      color: Palette.background,
      // Watch both dimensions. A wider window can make the keys taller too.
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      child: Center(
        heightFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            width: 780,
            padding: const EdgeInsets.all(16),
            child: TvKeyboard(
              key: ObjectKey(line.controller),
              focusNode: _keys,
              isDriven: true,
              shortcuts: line.shortcuts,
              onType: _type,
              onErase: () => _type(''),
              onDone: () {
                _show(null);
                line.onDone?.call();
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// Ends a page above the keyboard of the system, for one that scrolls: then nothing on it is out of reach while someone
/// types. Inside, that is the whole screen. Such a page stays where it is, see [KeyboardRoom].
class AboveKeyboard extends StatelessWidget {
  const AboveKeyboard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // The keyboard covers what the system has down there.
    final edges = media.viewPadding.copyWith(bottom: max(0, media.viewPadding.bottom - keyboard));
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: MediaQuery(
        data: media.copyWith(
          size: Size(media.size.width, max(0, media.size.height - keyboard)),
          padding: edges,
          viewPadding: edges,
          viewInsets: EdgeInsets.zero,
        ),
        child: child,
      ),
    );
  }
}
