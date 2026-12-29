import 'package:flutter/widgets.dart';

import '../theme.dart';

/// The whole row is the button and says whether it is on.
class FlagSwitch extends StatelessWidget {
  const FlagSwitch({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 28,
    padding: const EdgeInsets.all(3),
    alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
    decoration: BoxDecoration(color: on ? Palette.accent : Palette.textMuted, borderRadius: BorderRadius.circular(16)),
    child: const DecoratedBox(
      decoration: BoxDecoration(color: Palette.background, shape: BoxShape.circle),
      child: SizedBox.square(dimension: 22),
    ),
  );
}
