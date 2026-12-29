import 'package:flutter/widgets.dart';

import 'package:core/core.dart';

import '../i18n.dart';
import '../icons.dart';
import '../input/remote.dart';
import '../theme.dart';
import 'pressable.dart';
import 'tv_canvas.dart';

enum _KeyAction { type, number, shift, symbols, space, erase, turn, done }

class _Key {
  const _Key(this.text, {this.action = _KeyAction.type, this.width = 1, this.icon});

  /// One of a telephone, with letters on it.
  const _Key.number(String digit) : this(digit, action: _KeyAction.number);

  final String text;

  /// Shown in place of the [text].
  final IconData? icon;
  final _KeyAction action;
  final int width;

  String get letters => action == _KeyAction.number ? lettersOn(text) : '';

  /// Whether it types something that is among [next].
  bool leadsTo(Set<String> next) => switch (action) {
    // It is the space as well.
    _KeyAction.number when text == '0' => true,
    _KeyAction.type || _KeyAction.number => [text, ...letters.split('')].any(next.contains),
    _ => true,
  };
}

/// A digit came from the [KeyboardLayout.pad], or [isDialled] with the remote.
typedef NumberTyped = void Function(String digit, {required bool isDialled});

enum KeyboardLayout {
  /// For addresses, names and passwords.
  full,

  /// Letters and digits in alphabetical order, to stand beside results.
  plain,
  digits,

  /// Those of a telephone, to stand beside results.
  pad,
}

/// Our own on-screen keyboard, so typing is the same on every TV.
class TvKeyboard extends StatefulWidget {
  const TvKeyboard({
    super.key,
    required this.onType,
    required this.onErase,
    this.onDone,
    this.focusNode,
    this.shortcuts = const [],
    this.layout = KeyboardLayout.full,
    this.hasPoint = false,
    this.onLeave,
    this.onNumber,
    this.onTurn,
    this.next,
    this.isResting = false,
    this.onStir,
    this.isAutofocused = true,
    this.isDriven = false,
  });

  /// Text to add at the end. Several can arrive before the next frame, so the
  /// receiver keeps the text, not the keyboard.
  final ValueChanged<String> onType;
  final VoidCallback onErase;

  /// Without it there is no Done key, as when searching while typing.
  final VoidCallback? onDone;
  final FocusNode? focusNode;

  /// Whole pieces of text worth one key, such as `.com`.
  final List<String> shortcuts;

  final KeyboardLayout layout;

  /// Whether the digits have a point beside them, for numbers that can have one.
  final bool hasPoint;

  /// Called when going on past the edge. Returns whether focus moved.
  final bool Function()? onLeave;

  /// For digits that stand for letters as well. Without it those of a remote are typed as they are.
  final NumberTyped? onNumber;

  /// Changes between letters and the [KeyboardLayout.pad]. Null where there is only one of them.
  final VoidCallback? onTurn;

  /// The letters and digits that lead on to something. Keys without one are faint, but type all the same. Null when nobody
  /// knows.
  final Set<String>? next;

  /// Whether somebody types with the keys of the remote. Then no key here is highlighted, and select leaves the keyboard
  /// as well.
  final bool isResting;

  /// Called when somebody goes back to the keys here.
  final VoidCallback? onStir;
  final bool isAutofocused;

  /// A focused text field sends the controller presses here and keeps the real keyboard for itself.
  final bool isDriven;

  @override
  State<TvKeyboard> createState() => _TvKeyboardState();
}

class _TvKeyboardState extends State<TvKeyboard> {
  static const _letters = ['1234567890', 'qwertyuiop', 'asdfghjkl-', 'zxcvbnm._:'];
  static const _symbols = ['1234567890', r'!@#$%^&*()', '+=/\\|~`"\'?', '[]{}<>,;€£'];
  static const _plain = ['abcdef', 'ghijkl', 'mnopqr', 'stuvwx', 'yz1234', '567890'];
  static const _digits = ['123', '456', '789'];
  static const _keyHeight = 52.0;

  /// With letters under the digit.
  static const _padHeight = 66.0;
  static const _gap = 6.0;

  late int _row = _start.row;
  late int _column = _start.column;
  bool _isShifted = false;
  bool _isSymbols = false;
  bool _hasFocus = false;

  /// Whether what stands beside the keyboard comes after its left edge.
  bool get _isMirrored => Directionality.of(context) == TextDirection.rtl;

  bool get _isFull => widget.layout == KeyboardLayout.full;

  bool get _isPad => widget.layout == KeyboardLayout.pad;

  ({int row, int column}) get _start => switch (widget.layout) {
    // The first row of letters.
    KeyboardLayout.full => (row: 1, column: 0),
    KeyboardLayout.plain || KeyboardLayout.digits => (row: 0, column: 0),
    // From the middle nothing is far.
    KeyboardLayout.pad => (row: 1, column: 1),
  };

  @override
  void didUpdateWidget(TvKeyboard old) {
    super.didUpdateWidget(old);
    if (old.layout != widget.layout) {
      _row = _start.row;
      _column = _start.column;
    }
  }

  List<List<_Key>> get _padRows => [
    for (final row in _digits) [for (final digit in row.split('')) _Key.number(digit)],
    [
      if (widget.onTurn != null) _Key(t('letters'), action: _KeyAction.turn),
      const _Key.number('0'),
      _Key(t('delete'), action: _KeyAction.erase),
    ],
  ];

  List<List<_Key>> get _rows {
    if (_isPad) {
      return _padRows;
    }

    final characters = switch (widget.layout) {
      KeyboardLayout.full => _isSymbols ? _symbols : _letters,
      KeyboardLayout.plain => _plain,
      KeyboardLayout.digits || KeyboardLayout.pad => _digits,
    };
    return [
      for (final row in characters)
        [for (final character in row.split('')) _Key(_isShifted ? character.toUpperCase() : character)],
      if (widget.shortcuts.isNotEmpty) [for (final shortcut in widget.shortcuts) _Key(shortcut)],
      [
        if (_isFull) ...[
          _Key(t('shift'), action: _KeyAction.shift, width: 2),
          _Key(_isSymbols ? 'abc' : '#+=', action: _KeyAction.symbols, width: 2),
        ],
        if (widget.layout == KeyboardLayout.digits) ...[
          if (widget.hasPoint) const _Key('.'),
          const _Key('0'),
        ] else ...[
          if (widget.onTurn != null)
            _Key(t('number_keys'), icon: AppIcons.numberKeys, action: _KeyAction.turn, width: 2),
          _Key(t('space'), action: _KeyAction.space, width: 2),
        ],
        _Key(t('delete'), action: _KeyAction.erase, width: 2),
        if (widget.onDone != null) _Key(t('done'), action: _KeyAction.done, width: 2),
      ],
    ];
  }

  bool _onPress(RemotePress press) {
    if (widget.isResting) {
      return _onStir(press);
    }

    final rows = _rows;
    switch (press.key) {
      case RemoteKey.up when _row > 0:
        _moveTo(rows, _row - 1);
      case RemoteKey.down when _row < rows.length - 1:
        _moveTo(rows, _row + 1);
      case RemoteKey.left when _column > 0:
        setState(() => _column--);
      case RemoteKey.right when _column < rows[_row].length - 1:
        setState(() => _column++);
      case RemoteKey.left when _isMirrored:
        return widget.onLeave?.call() ?? true;
      case RemoteKey.right when !_isMirrored:
        return widget.onLeave?.call() ?? true;
      case RemoteKey.select:
        _use(rows[_row][_column], isRepeat: press.isRepeat);
      // At the edge of the keyboard the cursor in the field stays put.
      case RemoteKey.up || RemoteKey.down || RemoteKey.left || RemoteKey.right when widget.isDriven && _isFull:
        return true;
      case _:
        return false;
    }
    return true;
  }

  /// Whoever has typed with the remote wants to go on to what that found, or to use the keys here after all.
  bool _onStir(RemotePress press) {
    switch (press.key) {
      case RemoteKey.select:
        return widget.onLeave?.call() ?? true;
      case RemoteKey.right when !_isMirrored:
        return widget.onLeave?.call() ?? true;
      case RemoteKey.left when _isMirrored:
        return widget.onLeave?.call() ?? true;
      case RemoteKey.up || RemoteKey.down || RemoteKey.left || RemoteKey.right:
        widget.onStir?.call();
        return true;
      case _:
        return false;
    }
  }

  void _point(int row, int column) {
    widget.isResting ? widget.onStir?.call() : null;
    if (row == _row && column == _column) {
      return;
    }

    setState(() {
      _row = row;
      _column = column;
    });
  }

  /// Rows differ in how many keys they have, so this goes to the key straight above or below.
  void _moveTo(List<List<_Key>> rows, int row) {
    final centre = _centres(rows[_row])[_column];
    final distances = _centres(rows[row]).map((other) => (other - centre).abs()).toList();
    final nearest = distances.reduce((a, b) => a <= b ? a : b);
    setState(() {
      _row = row;
      _column = distances.indexOf(nearest);
    });
  }

  List<double> _centres(List<_Key> row) {
    final total = row.fold(0, (sum, key) => sum + key.width);
    var left = 0;
    return [for (final key in row) ((left += key.width) - key.width / 2) / total];
  }

  void _use(_Key key, {bool isRepeat = false}) {
    if (key.action == _KeyAction.erase) {
      return widget.onErase();
    }

    if (isRepeat) {
      return;
    }

    switch (key.action) {
      case _KeyAction.type:
        _type(key.text);
      case _KeyAction.number:
        widget.onNumber!(key.text, isDialled: false);
      case _KeyAction.turn:
        widget.onTurn!();
      case _KeyAction.space:
        _type(' ');
      case _KeyAction.shift:
        setState(() => _isShifted = !_isShifted);
      case _KeyAction.symbols:
        setState(() => _isSymbols = !_isSymbols);
      case _KeyAction.done:
        widget.onDone!();
      case _KeyAction.erase:
        break;
    }
  }

  void _type(String text) {
    widget.onType(text);
    if (_isShifted) {
      setState(() => _isShifted = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    // The letters stay where they are on every keyboard.
    textDirection: TextDirection.ltr,
    child: RemoteArea(
      focusNode: widget.focusNode,
      isAutofocused: widget.isAutofocused && !widget.isDriven,
      canFocus: !widget.isDriven,
      onPress: _onPress,
      onCharacter: _type,
      onNumber: switch (widget.onNumber) {
        final NumberTyped type => (digit) => type(digit, isDialled: true),
        null => null,
      },
      canBeginWithDash: false,
      onErase: widget.onErase,
      onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: _gap,
        children: [
          for (final (row, keys) in _rows.indexed)
            Row(
              spacing: _gap,
              children: [
                for (final (column, key) in keys.indexed)
                  Expanded(
                    flex: key.width,
                    child: Pressable(
                      onPress: () => _use(key),
                      onHighlight: ({required isPointed}) => _point(row, column),
                      isTyping: true,
                      child: _KeyCap(
                        of: key,
                        // Seven rows of keys stand under a line of text in the search.
                        height: (_isPad ? _padHeight : _keyHeight) - TvCanvas.missingHeight(context) / 14,
                        isFocused:
                            (widget.isDriven || _hasFocus) && !widget.isResting && row == _row && column == _column,
                        isOn: _isShifted && key.action == _KeyAction.shift,
                        isFaint: !(widget.next == null || key.leadsTo(widget.next!)),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    required this.of,
    required this.height,
    required this.isFocused,
    required this.isOn,
    required this.isFaint,
  });

  final _Key of;
  final double height;
  final bool isFocused;
  final bool isOn;
  final bool isFaint;

  Color get _color {
    final color = isFocused || isOn ? Palette.onFocus : Palette.text;
    return isFaint ? color.withValues(alpha: 0.35) : color;
  }

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: isFocused ? Palette.focus : (isOn ? Palette.accent : Palette.surfaceRaised),
      borderRadius: BorderRadius.circular(8),
    ),
    child: switch (of) {
      _Key(icon: final icon?) => Icon(icon, size: 24, color: _color, semanticLabel: of.text),
      _Key(action: _KeyAction.number) => _number(),
      _ => _label(of.text),
    },
  );

  Text _label(String text) => Text(text, style: TextStyles.label.copyWith(fontSize: 19, color: _color));

  Widget _number() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(of.text, style: TextStyles.label.copyWith(fontSize: 22, height: 1.1, color: _color)),
      if (of.letters.isNotEmpty)
        Text(
          of.letters,
          style: TextStyles.label.copyWith(fontSize: 15, height: 1.2, letterSpacing: 1.5, color: _color),
        ),
    ],
  );
}
