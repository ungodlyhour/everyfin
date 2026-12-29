import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../input/hands.dart';
import '../scope.dart';
import '../theme.dart';
import 'desk_text.dart';
import 'digit_pad.dart';
import 'observe.dart';
import 'room.dart';
import 'step_page.dart';
import 'tv_keyboard.dart';

/// Shows one of the digits, or room for it while there is none yet. At a desk one [isNext].
typedef DigitCell = Widget Function(String? digit, {required bool isNext});

/// A number of a certain [length], such as a PIN, and what it is typed with. [controller] holds the digits. At a desk
/// they are typed on the keyboard, or clicked. In a hand its keys are as wide as the room there is.
class DigitInput extends StatefulWidget {
  const DigitInput({
    super.key,
    required this.controller,
    required this.length,
    required this.label,
    required this.onChanged,
    required this.cell,
    this.isSecret = false,
    this.focusNode,
    this.spacing = 12,
    this.message = '',
    this.messageHeight = 54,
    this.above = const [],
    this.below = const [],
    this.keysHeight,
  });

  static const _keyboardWidth = 340.0;

  /// How wide the keys are where they stand beside the digits, and how much of the room that is.
  static const _leastBeside = 176.0;
  static const _mostBeside = 268.0;
  static const _shareBeside = 0.36;

  /// What a low page keeps above and below its keys.
  static const _aroundKeys = 60.0;

  final TextEditingController controller;
  final int length;

  /// See [DeskText.label].
  final String label;

  /// Called for what is typed here, not for what is put into [controller].
  final ValueChanged<String> onChanged;

  final DigitCell cell;

  /// See [DeskText.isHidden].
  final bool isSecret;

  /// Goes to where they are typed. Without one there is nothing else on the page.
  final FocusNode? focusNode;
  final double spacing;

  /// Stands below the digits, in a room of its own so that nothing moves when it comes.
  final String message;
  final double messageHeight;

  /// What the digits are for, and what else there is to choose. On a low page the keys stand beside all of it.
  final List<Widget> above;
  final List<Widget> below;

  /// What there is for the keys of a hand from top to bottom, where that is less than they would like.
  final double? keysHeight;

  void _change(String digits) {
    controller.value = TextEditingValue(
      text: digits,
      // Where the keyboard goes on.
      selection: TextSelection.collapsed(offset: digits.length),
    );
    onChanged(digits);
  }

  void _type(String text) {
    if (controller.text.length < length && int.tryParse(text) != null) {
      _change(controller.text + text);
    }
  }

  void _erase() {
    if (controller.text.isNotEmpty) {
      _change(controller.text.characters.skipLast(1).string);
    }
  }

  @override
  State<DigitInput> createState() => _DigitInputState();

  Widget _build(BuildContext context, FocusNode? keys) {
    final hasTextInput = ServicesScope.of(context).platform.hasTextInput;
    final isInHand = StepPage.suits(context);
    final digits = [
      if (hasTextInput) _typedOver(_cells(isTyped: true), keys) else _cells(isTyped: false),
      _buildMessage(isInHand: isInHand),
    ];
    Widget pad(Size room) => keys == null
        ? DigitPad(keySize: DigitPad.keyIn(room), onType: _type, onErase: _erase)
        : SizedBox.fromSize(
            size: room,
            child: FittedBox(fit: BoxFit.scaleDown, child: _keys(keys)),
          );

    if (isInHand) {
      return LayoutBuilder(
        builder: (context, room) {
          final width = room.maxWidth;
          if (Room.of(context).isLow) {
            final height = keysHeight ?? MediaQuery.heightOf(context) - 2 * _aroundKeys;
            return _buildBeside(digits, pad(Size((width * _shareBeside).clamp(_leastBeside, _mostBeside), height)));
          }
          return _buildBelow(digits, pad(Size(width, keysHeight ?? DigitPad.bestHeight)));
        },
      );
    }

    return _buildBelow(digits, hasTextInput && keys == null ? DigitPad(onType: _type, onErase: _erase) : _keys(keys));
  }

  Widget _keys(FocusNode? keys) => SizedBox(
    width: _keyboardWidth,
    child: TvKeyboard(
      layout: KeyboardLayout.digits,
      focusNode: keys ?? focusNode,
      isDriven: keys != null,
      onType: _type,
      onErase: _erase,
    ),
  );

  /// With large texts it can need more than that.
  Widget _buildMessage({required bool isInHand}) => ConstrainedBox(
    constraints: BoxConstraints(minHeight: messageHeight, maxHeight: isInHand ? double.infinity : messageHeight),
    child: Center(
      heightFactor: 1,
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: TextStyles.body.copyWith(color: isInHand ? Palette.problem : Palette.accent),
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );

  Widget _buildBelow(List<Widget> digits, Widget keys) =>
      Column(mainAxisSize: MainAxisSize.min, children: [...above, ...digits, keys, ...below]);

  Widget _buildBeside(List<Widget> digits, Widget keys) => Row(
    spacing: 24,
    children: [
      Expanded(
        child: Column(mainAxisSize: MainAxisSize.min, children: [...above, ...digits, ...below]),
      ),
      keys,
    ],
  );

  /// Smaller where a page is too narrow for so many beside each other.
  Widget _cells({required bool isTyped}) => Directionality(
    textDirection: TextDirection.ltr,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, focusNode]),
        builder: (context, _) {
          final digits = controller.text.characters;
          final next = isTyped && (focusNode?.hasFocus ?? true) ? digits.length : null;
          return Row(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing,
            children: [for (var i = 0; i < length; i++) cell(digits.elementAtOrNull(i), isNext: i == next)],
          );
        },
      ),
    ),
  );

  /// The text itself is not to be seen, so that pasting, erasing and reading aloud work as in any other.
  Widget _typedOver(Widget cells, FocusNode? keys) => GestureDetector(
    onTap: focusNode?.requestFocus,
    child: Stack(
      children: [
        cells,
        Positioned.fill(
          child: DeskText(
            controller: controller,
            label: label,
            focusNode: focusNode,
            onChanged: onChanged,
            isHidden: isSecret,
            isPrivate: true,
            isUnseen: true,
            digitKeys: keys,
            formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
          ),
        ),
      ],
    ),
  );
}

class _DigitInputState extends State<DigitInput> {
  final _keys = FocusNode();

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hands = Hands.forGamepadKeyboard(context);
    return hands == null
        ? widget._build(context, null)
        : Observe(
            hands.gamepad,
            builder: (context, byController) => widget._build(context, byController ? _keys : null),
          );
  }
}
