/// Whether somebody may still watch today.
enum TimeState {
  on,

  /// The time is over, but the episode that plays may finish. Nothing else begins.
  finishing,
  over,
}

/// How long somebody may still watch today, as the plugin on the server says.
class TimeToday {
  const TimeToday({required this.state, required this.whole, required this.left, this.next});

  /// As long as nobody has said when there is more.
  static const over = TimeToday(state: TimeState.over, whole: Duration.zero, left: Duration.zero);

  /// Only an explicit answer can lift a limit.
  static TimeToday? answer(Object? json) => switch (json) {
    {'state': 'off'} => null,
    _ => read(json) ?? (throw const FormatException('No answer about time')),
  };

  /// Null for whoever has no limit, and for anything that the plugin would not say.
  static TimeToday? read(Object? json) => switch (json) {
    {'state': final String name, 'minutes': final int minutes, 'left': final int left} => switch (TimeState.values
        .asNameMap()[name]) {
      final TimeState state => TimeToday(
        state: state,
        whole: Duration(minutes: minutes),
        left: Duration(seconds: left),
        next: switch (json['next']) {
          final String next => DateTime.tryParse(next),
          _ => null,
        },
      ),
      null => null,
    },
    _ => null,
  };

  final TimeState state;

  /// For all of the day.
  final Duration whole;
  final Duration left;

  /// When there is more. Null when nobody knows.
  final DateTime? next;

  bool get isOver => state != TimeState.on;

  /// Whether nobody could ever use that up, which is as good as no limit.
  bool get isWholeDay => whole >= const Duration(days: 1);

  /// After somebody has [watched] some more. Only the server says that it is over.
  TimeToday after(Duration watched) =>
      TimeToday(state: state, whole: whole, left: watched < left ? left - watched : Duration.zero, next: next);
}
