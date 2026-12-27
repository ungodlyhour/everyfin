import 'package:core/core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../format.dart';
import '../theme.dart';
import 'line_mouse.dart';
import 'mark_motion.dart';

/// What stands above a line without pictures while a key runs along it, and afterwards. A skip needs no more than the time
/// at its beginning, and a hand brings its own.
class MarkLabel extends StatelessWidget {
  const MarkLabel({super.key, required this.mark, required this.share, required this.describe});

  /// Between it and the line.
  static const gap = 10.0;

  /// Whoever has this built does it again when the mark moves.
  final LineMark mark;

  /// See [MarkMotion].
  final ValueListenable<double> share;

  /// What there is at a place.
  final String Function(Duration place) describe;

  @override
  Widget build(BuildContext context) {
    final target = mark.target.value;
    final sign = mark.sign.value;
    final steps = mark.steps;
    if (target == null || sign == null && steps == null) {
      return const SizedBox.shrink();
    }

    Widget step(Aim aim) => aim.place == target ? const SizedBox.shrink() : StepLabel(formatClock(aim.place));
    return LayoutBuilder(
      builder: (context, line) => AboveMark(
        share: share,
        beside: steps == null ? null : (before: step(steps.back), after: step(steps.on)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: line.maxWidth),
          child: sign == null ? LineLabel(describe(target)) : LineLabel(formatClock(target), sign: formatRun(sign)),
        ),
      ),
    );
  }
}

/// Where the next press leads, in words.
class StepLabel extends StatelessWidget {
  const StepLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: Palette.surface, borderRadius: BorderRadius.circular(Sizes.radius)),
    child: Text(
      text,
      style: TextStyles.small.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      maxLines: 1,
    ),
  );
}
