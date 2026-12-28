import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import '../../components/observe.dart';
import '../../components/spoken_heading.dart';
import '../../components/while_in_front.dart';
import '../../constants.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../../time_words.dart';

/// Says how much of today is left. Takes no room for whoever may watch for as long as they like.
class TimeSign extends StatelessWidget {
  const TimeSign({super.key, this.padding = EdgeInsets.zero}) : _isNearEnd = false, _style = null;

  /// Only when that is so little that it matters to somebody who is watching.
  const TimeSign.nearEnd({super.key, this.padding = EdgeInsets.zero, required TextStyle style})
    : _isNearEnd = true,
      _style = style;

  final EdgeInsetsGeometry padding;
  final bool _isNearEnd;
  final TextStyle? _style;

  @override
  Widget build(BuildContext context) {
    final time = SessionScope.of(context).time;
    return ObserveWhat(
      [time.today],
      read: () => _isNearEnd && !_isLittle(time.today.value) ? null : describeToday(time.today.value),
      builder: (context, words) => words == null
          ? const SizedBox.shrink()
          : WhileInFront(
              // Somebody may watch elsewhere meanwhile.
              every: waitingLife,
              onTurn: () => unawaited(time.ask()),
              catchesUp: true,
              child: Padding(
                padding: padding,
                child: SpokenAside(
                  child: Text(words, style: _style ?? TextStyles.label.copyWith(color: Palette.textMuted)),
                ),
              ),
            ),
    );
  }

  static bool _isLittle(TimeToday? today) => today != null && today.left <= littleTime;
}
