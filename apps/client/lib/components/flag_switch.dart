import 'package:flutter/widgets.dart';

import '../theme.dart';

/// Whether something is on, as a switch. It is the row around it that people press. On is told from off by where the knob
/// is and by what is filled, and not by the colour alone.
class FlagSwitch extends StatelessWidget {
  const FlagSwitch({super.key, required this.isOn, this.isFocused = false, this.isEnabled = true});

  static const size = Size(46, 28);
  static const _knobOn = 20.0;
  static const _knobOff = 14.0;
  static const _pace = Duration(milliseconds: 140);

  final bool isOn;

  /// Whether the row around it is lit up.
  final bool isFocused;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final line = isFocused ? Palette.surfaceRaised : Palette.textMuted;
    final filled = switch (isFocused) {
      _ when !isEnabled => Palette.textMuted,
      true => Palette.onFocus,
      false => Palette.accent,
    };
    final knob = isOn ? _knobOn : _knobOff;
    return AnimatedContainer(
      duration: _pace,
      width: size.width,
      height: size.height,
      padding: EdgeInsets.symmetric(horizontal: (size.height - knob) / 2 - _line),
      alignment: isOn ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        color: isOn ? filled : Palette.clear,
        border: Border.all(color: isOn ? filled : line, width: _line),
        borderRadius: BorderRadius.circular(size.height / 2),
      ),
      child: AnimatedContainer(
        duration: _pace,
        width: knob,
        height: knob,
        decoration: BoxDecoration(
          color: switch (isOn) {
            false => line,
            true when isFocused => Palette.focus,
            true => Palette.surface,
          },
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  static const _line = 2.0;
}
