import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../components/single_stop.dart';
import '../../i18n.dart';
import '../../theme.dart';

/// The start of a longer text. Select opens the rest. Its paragraphs follow each other in the same line here. So as much of
/// it as possible is there, such as whose film it is, and three dots say so when there is more: after the end of a
/// paragraph there would be none.
class Story extends StatelessWidget {
  const Story({
    super.key,
    required this.text,
    required this.lineCount,
    required this.onSelect,
    required this.focusNode,
  });

  /// Room around the text for the highlight. Whatever is above lines up with it.
  static const inset = 14.0;
  static const _space = 8.0;
  static final _breaks = RegExp(r'\s*\n\s*');

  /// What it takes at most.
  static double heightFor(BuildContext context, int lineCount) =>
      (_lineOf(context) * lineCount).ceilToDouble() + 2 * _space;

  /// How many lines have room in a [height], and one in any case.
  static int linesIn(BuildContext context, double height) => max(1, (height - 2 * _space) ~/ _lineOf(context));

  static double _lineOf(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(TextStyles.body.fontSize!) * TextStyles.body.height!;

  final String? text;
  final int lineCount;
  final VoidCallback onSelect;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final text = (this.text ?? '').replaceAll(_breaks, ' ');
    // Pressing what is around it does not open it.
    return Semantics(
      container: true,
      button: true,
      child: SingleStop(
        focusNode: focusNode,
        onSelect: onSelect,
        builder: (_, {required isFocused}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: inset, vertical: _space),
          decoration: BoxDecoration(
            color: isFocused ? Palette.surfaceRaised : Palette.clear,
            borderRadius: BorderRadius.circular(Sizes.radius),
          ),
          child: Text(
            text.isEmpty ? t('about_more') : text,
            style: text.isEmpty ? TextStyles.body.copyWith(color: Palette.textMuted) : TextStyles.body,
            maxLines: lineCount,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}
