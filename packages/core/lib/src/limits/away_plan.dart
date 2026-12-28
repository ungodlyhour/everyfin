import 'time_today.dart';

/// A day as the server has planned it for a device that counts by itself.
class AwayDay {
  const AwayDay({
    required this.day,
    required this.from,
    required this.whole,
    required this.left,
    required this.counted,
  });

  static AwayDay? _read(Object? json) => switch (json) {
    {
      'day': final String day,
      'from': final String from,
      'minutes': final int minutes,
      'left': final int left,
      'counted': final num counted,
    } =>
      switch (DateTime.tryParse(from)) {
        final DateTime from => AwayDay(
          day: day,
          from: from.toUtc(),
          whole: Duration(minutes: minutes),
          left: Duration(seconds: left),
          counted: Duration(milliseconds: (counted * Duration.millisecondsPerSecond).round()),
        ),
        null => null,
      },
    _ => null,
  };

  /// Its date, where these people live. The server knows it by that.
  final String day;

  /// It ends when the next one begins.
  final DateTime from;
  final Duration whole;

  /// As far as the server knew.
  final Duration left;

  /// How much of what is gone the server knew from this device.
  final Duration counted;
}

/// By what a device counts that films may be taken along on although somebody's time is limited: what the server has said last
/// of each day until this is over.
class AwayPlan {
  const AwayPlan._({required this.json, required this.now, required this.until, required this.days});

  /// Null for anything that the plugin would not say.
  static AwayPlan? read(Object? json) {
    if (json case {'now': final String now, 'until': final String until, 'days': final List<Object?> all}) {
      final days = [...all.map(AwayDay._read).nonNulls];
      if ((DateTime.tryParse(now), DateTime.tryParse(until)) case (
        final DateTime now,
        final DateTime until,
      ) when days.isNotEmpty) {
        return AwayPlan._(json: json, now: now.toUtc(), until: until.toUtc(), days: days);
      }
    }
    return null;
  }

  final Object? json;

  /// When the server said this, by its own clock.
  final DateTime now;

  /// From then on the server has to be asked again.
  final DateTime until;

  /// One after another, from the one on which this was said.
  final List<AwayDay> days;

  /// The day that it is at [time].
  AwayDay dayAt(DateTime time) => days.lastWhere((day) => !day.from.isAfter(time), orElse: () => days.first);

  /// How it stands on the day at [time], when [used] has been watched of each since this was said.
  TimeToday readAt(DateTime time, {required Duration Function(AwayDay day) used}) {
    final today = dayAt(time);
    Duration leftOf(AwayDay day) {
      final left = day.left - used(day);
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
