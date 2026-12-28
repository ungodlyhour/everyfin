import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'format.dart';
import 'i18n.dart';

/// `48 min left today`. Null for whoever may watch for as long as they like.
String? describeToday(TimeToday? today) => _isWorthSaying(today)
    ? (today!.isOver ? t('time_none_today') : t('time_today', {'time': formatMinutes(_roundUp(today.left))}))
    : null;

/// The same where there is room for no more than a word or two.
String? describeTodayShort(TimeToday? today) =>
    _isWorthSaying(today) ? (today!.isOver ? t('time_none') : formatLeft(_roundUp(today.left))) : null;

/// Why nothing longer is proposed to people of whom somebody has [least] left today. Whose time that is stays between
/// them. Null while nobody has a limit.
String? describeLeast(TimeToday? least) => least == null
    ? null
    : (least.isOver ? t('picks_time_over') : t('picks_time', {'time': formatMinutes(_roundUp(least.left))}));

/// The minute that has begun is still theirs. The server says it the same way: with ten minutes left it is a moment later
/// when somebody reads that.
Duration _roundUp(Duration left) => Duration(minutes: (left.inSeconds / Duration.secondsPerMinute).ceil());

/// `1h 12m watched today · 48 min left`, for whoever looks after them.
String describeChild(ChildTime child) => switch (child.today) {
  final TimeToday today when !today.isWholeDay => [
    t('child_watched', {
      'time': child.used.inMinutes < 1 ? t('minutes_short', {'minutes': 0}) : formatMinutes(child.used),
    }),
    describeTodayShort(today)!,
  ].join('  ·  '),
  _ => t(child.limit.days.isEmpty ? 'child_no_limit' : 'child_no_limit_today'),
};

bool _isWorthSaying(TimeToday? today) => today != null && !today.isWholeDay;

/// `There's more tomorrow.` Null when nobody knows.
String? describeNextTime(TimeToday today, {required DateTime now}) {
  final next = today.next?.toLocal();
  if (next == null || next.isBefore(now)) {
    return null;
  }

  return switch (daysBetween(now, next)) {
    // Late in the evening is still the day before.
    0 => t('time_next_at', {'time': formatTime(next)}),
    1 => t('time_next_tomorrow'),
    _ => t('time_next_day', {'day': t('weekday_${next.weekday}')}),
  };
}

/// Why [item] does not end today when it goes on from [position]. Null when it does.
String? describeTimeFor(BaseItemDto item, TimeToday? today, {required Duration position, required DateTime now}) {
  if (!_isWorthSaying(today) || !item.takesTime) {
    return null;
  }

  if (today!.isOver) {
    return [t('time_over_note'), ?describeNextTime(today, now: now)].join(' ');
  }

  // Nobody knows how much of a series they want to see.
  final rest = item.isHolder ? Duration.zero : (item.runtime ?? Duration.zero) - position;
  final allowed = today.left + (item.type == BaseItemKind.episode ? finishLimit : Duration.zero);
  return rest > allowed
      ? t('time_short', {'length': formatMinutes(rest), 'time': formatMinutes(_roundUp(today.left))})
      : null;
}
