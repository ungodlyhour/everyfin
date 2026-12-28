import 'time_today.dart';

typedef Stretch = ({DateTime from, DateTime to});

/// A day starts when the server says, including either side of a change of summer time.
typedef AwayDay = ({DateTime from, DateTime to, Duration whole, Duration left});

class AwayPlan {
  const AwayPlan._(this.json, this.now, this.days, this._covered);

  final Object json;
  final DateTime now;
  final List<AwayDay> days;
  final List<Stretch> _covered;

  DateTime get until => days.last.to;

  static final _instant = RegExp(r'^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d{1,7})?Z$');

  static DateTime readTime(Object? value) {
    if (value is String && _instant.hasMatch(value)) {
      final time = DateTime.parse(value);
      if (time.year >= 1970 && time.year <= 9999 && time.toIso8601String().startsWith(value.substring(0, 19))) {
        return time;
      }
    }
    throw const FormatException('Invalid server time');
  }

  static Stretch readStretch(Object? json) {
    if (json case {'from': final from, 'to': final to}) {
      final part = (from: readTime(from), to: readTime(to));
      if (part.from.isBefore(part.to) && part.to.difference(part.from) <= const Duration(hours: 27)) {
        return part;
      }
    }
    throw const FormatException('Invalid viewing time');
  }

  static AwayPlan read(Object? json) {
    if (json case {
      'now': final now,
      'until': final until,
      'covered': final List<Object?> covered,
      'days': final List<Object?> all,
    } when all.length == 30) {
      final days = <AwayDay>[];
      var end = readTime(until);
      for (final one in all.reversed) {
        if (one case {
          'from': final start,
          'minutes': final int minutes,
          'left': final int left,
        } when minutes >= 0 && minutes < 1000000 && left >= 0 && left <= (minutes + 1) * 60) {
          final from = readTime(start);
          final length = end.difference(from);
          if (length >= const Duration(hours: 21) && length <= const Duration(hours: 27)) {
            days.add((from: from, to: end, whole: Duration(minutes: minutes), left: Duration(seconds: left)));
            end = from;
            continue;
          }
        }
        throw const FormatException('Invalid day');
      }
      final at = readTime(now);
      if (!at.isBefore(end) && at.isBefore(days.last.to)) {
        return AwayPlan._(json, at, days.reversed.toList(), covered.map(readStretch).toList());
      }
    }
    throw const FormatException('Invalid plan');
  }

  DateTime endOfDay(DateTime time) => days.firstWhere((day) => day.to.isAfter(time), orElse: () => days.last).to;

  /// The server has already subtracted these moments, even when it saw them on another player.
  Duration _uncovered(DateTime from, DateTime to) {
    var cost = Duration.zero;
    for (final part in _covered) {
      if (!part.from.isBefore(to)) {
        break;
      }
      if (part.to.isAfter(from)) {
        if (part.from.isAfter(from)) {
          cost += part.from.difference(from);
        }
        from = part.to;
      }
    }
    return from.isBefore(to) ? cost + to.difference(from) : cost;
  }

  TimeToday readAt(DateTime time, List<Stretch> watched) {
    final today = days.firstWhere((day) => day.to.isAfter(time));
    Duration leftOf(AwayDay day) {
      var left = day.left;
      for (final part in watched) {
        if (part.to.isAfter(day.from) && part.from.isBefore(day.to)) {
          final from = part.from.isBefore(day.from) ? day.from : part.from;
          final to = part.to.isAfter(day.to) ? day.to : part.to;
          left -= _uncovered(from, to);
        }
      }
      return left.isNegative ? Duration.zero : left;
    }

    final left = leftOf(today);
    return TimeToday(
      state: left > Duration.zero ? TimeState.on : TimeState.over,
      whole: today.whole,
      left: left,
      next: days.where((day) => day.from.isAfter(today.from) && leftOf(day) > Duration.zero).firstOrNull?.from,
    );
  }
}
