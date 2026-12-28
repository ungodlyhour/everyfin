import 'dart:async';
import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../observable.dart';
import 'time_today.dart';

/// How long somebody may watch in a day, in minutes. All of a day is as good as no limit.
class DayLimit {
  const DayLimit({this.every, this.days = const {}});

  static const wholeDay = 24 * 60;

  /// As the plugin names them, from Monday on.
  static const _names = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];

  static DayLimit _read(Object? minutes, Object? days) => DayLimit(
    every: minutes is int ? minutes : null,
    days: {
      if (days case final Map<String, Object?> days)
        for (final (index, name) in _names.indexed)
          if (days[name] case final int minutes) index + 1: minutes,
    },
  );

  /// On each day that has no time of its own. Null is for as long as they like.
  final int? every;

  /// The days that have, by their numbers: 1 is Monday, as in [DateTime.weekday].
  final Map<int, int> days;

  DayLimit withEvery(int? minutes) => DayLimit(every: minutes, days: days);

  /// Null has it like every day.
  DayLimit withDay(int weekday, int? minutes) => DayLimit(
    every: every,
    days: {...days, weekday: ?minutes}..removeWhere((day, _) => day == weekday && minutes == null),
  );

  Map<String, Object?> get _json => {
    'minutes': every,
    'days': {for (final MapEntry(key: day, value: minutes) in days.entries) _names[day - 1]: minutes},
  };
}

/// Somebody whose time an administrator can set, and how it stands with them today.
class ChildTime {
  const ChildTime({
    required this.id,
    required this.name,
    required this.limit,
    required this.today,
    required this.used,
    required this.extra,
    required String rev,
  }) : _rev = rev;

  /// Null for anything that the plugin would not say.
  static ChildTime? _read(Object? json) => switch (json) {
    {
      'id': final String id,
      'name': final String name,
      'rev': final String rev,
      'today': final Map<String, Object?> today,
    } =>
      ChildTime(
        id: id,
        name: name,
        limit: DayLimit._read(json['minutes'], json['days']),
        today: TimeToday.read(today),
        used: _readSeconds(today['used']),
        extra: _readSeconds(today['extra']),
        rev: rev,
      ),
    _ => null,
  };

  static Duration _readSeconds(Object? seconds) => Duration(seconds: seconds is int ? seconds : 0);

  final String id;
  final String name;
  final DayLimit limit;

  /// Null for whoever has no limit.
  final TimeToday? today;

  /// How long they have watched today. Nobody counts that without a limit.
  final Duration used;

  /// What they were given for today alone.
  final Duration extra;

  /// Which limit this is. Whoever changes it says so, and is refused when somebody else was quicker.
  final String _rev;

  ChildTime _with(DayLimit limit) =>
      ChildTime(id: id, name: name, limit: limit, today: today, used: used, extra: extra, rev: _rev);
}

/// Somebody else has changed the same meanwhile. What they have set is there now.
class ChangedMeanwhile implements Exception {
  const ChangedMeanwhile();
}

/// How long the people on a server may watch, for its administrators.
class Children {
  Children({required JellyfinClient client, required DateTime Function() now, required bool Function() knowsPlace})
    : _client = client,
      _now = now,
      _knowsPlace = knowsPlace;

  static const _address = '/everyfin/api/limits/1/people';

  final JellyfinClient _client;
  final DateTime Function() _now;

  /// Whether this device knows in which time zone it is.
  final bool Function() _knowsPlace;
  final _random = Random();

  /// By their names. Null until it has been asked for.
  final all = Observable<List<ChildTime>?>(null);

  /// The same as the server has it.
  List<ChildTime> _known = const [];

  /// What shows already, and the server has not taken yet.
  final _wanted = <String, DayLimit>{};

  /// Changes go out one after another, because each has to know the one before.
  Future<void> _last = Future.value();

  /// Counts them. What was asked before one of them may say how it was then.
  int _changes = 0;

  ChildTime? find(String id) => all.value?.where((child) => child.id == id).firstOrNull;

  Future<void> load() async {
    final changes = _changes;
    final said = await _client.send('GET', _address);
    if (changes == _changes) {
      _known = switch (said) {
        {'people': final List<Object?> people} => [...people.map(ChildTime._read).nonNulls],
        _ => throw const FormatException('Nobody is in there'),
      };
      _show();
    }
  }

  /// Sets how long somebody may watch from now on. It shows at once, and goes back when the server does not take it.
  /// Throws [ChangedMeanwhile] when somebody else was quicker.
  Future<void> set(String id, DayLimit limit) {
    _wanted[id] = limit;
    _show();
    return _take(() async {
      // Somebody wants something else by now, or has not seen what another one has set.
      if (_wanted[id] != limit) {
        return;
      }

      try {
        final rev = _known.firstWhere((child) => child.id == id)._rev;
        _receive(await _ask('PUT', '/$id', {...limit._json, 'rev': rev, 'offsets': ?_offsets}));
      } on RequestRejected catch (error) {
        _wanted.remove(id);
        if (error.statusCode != 409) {
          rethrow;
        }

        await load();
        throw const ChangedMeanwhile();
      } finally {
        if (_wanted[id] == limit) {
          _wanted.remove(id);
        }
        _show();
      }
    });
  }

  /// Gives somebody so many [minutes] more for today, or takes them back when they are below 0.
  Future<void> give(String id, int minutes) {
    // A line that breaks has it sent again, and it counts once.
    final order = '${_now().microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';
    return _take(() async => _receive(await _ask('POST', '/$id/today', {'more': minutes, 'order': order})));
  }

  Future<ChildTime> _ask(String method, String path, Map<String, Object?> body) async =>
      ChildTime._read(await _client.send(method, '$_address$path', body: body)) ??
      (throw const FormatException('Nobody'));

  Future<void> _take(Future<void> Function() change) {
    _changes++;
    final turn = _last.then((_) => change());
    _last = turn.onError<Exception>((_, _) {});
    return turn;
  }

  void _receive(ChildTime child) {
    _changes++;
    _known = [for (final other in _known) other.id == child.id ? child : other];
    _show();
  }

  void _show() => all.value = [
    for (final child in _known)
      switch (_wanted[child.id]) {
        final DayLimit limit => child._with(limit),
        null => child,
      },
  ];

  /// How far this device is from UTC in each month of this year, in minutes. The server finds the time zone by it, as many
  /// devices do not know its name. Null when this one has it wrong.
  List<int>? get _offsets => _knowsPlace()
      ? [
          for (var month = 1; month <= 12; month++)
            DateTime.utc(_now().toUtc().year, month, 1, 12).toLocal().timeZoneOffset.inMinutes,
        ]
      : null;
}
