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

/// A phone or a tablet of somebody that can count by itself, so that they may take films along on it.
class AwayDevice {
  const AwayDevice({required this.id, required this.name, this.seen});

  /// Null for anything that the plugin would not say.
  static AwayDevice? _read(Object? json) => switch (json) {
    {'id': final String id, 'name': final String name} => AwayDevice(
      id: id,
      name: name,
      seen: switch (json['seen']) {
        final String seen => DateTime.tryParse(seen),
        _ => null,
      },
    ),
    _ => null,
  };

  final String id;
  final String name;

  /// When it was last used. Null when they are not signed in there any more.
  final DateTime? seen;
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
    required this.device,
    required this.devices,
    this.previousUntil,
    required String rev,
    int origin = 0,
  }) : _rev = rev,
       _origin = origin;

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
        previousUntil: switch (json['previousUntil']) {
          final String until => DateTime.tryParse(until),
          _ => null,
        },
        device: AwayDevice._read(json['device']),
        devices: switch (json['devices']) {
          final List<Object?> devices => [...devices.map(AwayDevice._read).nonNulls],
          // The plugin is from before there was a choice.
          _ => null,
        },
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

  /// The one device on which they may take films along. Null for none.
  final AwayDevice? device;

  /// Those among which there is a choice. Null when the server has none to offer at all.
  final List<AwayDevice>? devices;

  /// When the last plan on a previous device that has not heard of the change runs out.
  final DateTime? previousUntil;

  /// Which limit this is. Whoever changes it says so, and is refused when somebody else was quicker.
  final String _rev;

  /// Another one whenever somebody else has set the limit, as far as this app has heard. What it sets itself changes nothing
  /// about it.
  final int _origin;

  ChildTime _with({DayLimit? limit, int? origin}) => ChildTime(
    id: id,
    name: name,
    limit: limit ?? this.limit,
    today: today,
    used: used,
    extra: extra,
    device: device,
    devices: devices,
    previousUntil: previousUntil,
    rev: _rev,
    origin: origin ?? _origin,
  );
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

  /// How many of them the server has not answered yet.
  int _open = 0;

  /// Counts what others have set, see [ChildTime._origin].
  int _origins = 0;

  ChildTime? find(String id) => _find(all.value ?? const [], id);

  static ChildTime? _find(List<ChildTime> children, String id) => children.where((child) => child.id == id).firstOrNull;

  Future<void> load() async {
    final changes = _changes;
    final children = await _fetch();
    // What it says while one of them is on its way may be of that one already, and look like that of somebody else.
    if (changes == _changes && _open == 0) {
      _replace(children);
    }
  }

  Future<List<ChildTime>> _fetch() async => switch (await _client.send('GET', _address)) {
    {'people': final List<Object?> people} => [...people.map(ChildTime._read).nonNulls],
    _ => throw const FormatException('Nobody is in there'),
  };

  void _replace(List<ChildTime> children) {
    _known = [for (final child in children) _follow(child, isOwn: false)];
    _show();
  }

  /// [child] with whether that is still the limit that is known here, or what this app has made of it.
  ChildTime _follow(ChildTime child, {required bool isOwn}) => child._with(
    origin: switch (_find(_known, child.id)) {
      final ChildTime before when isOwn || before._rev == child._rev => before._origin,
      _ => ++_origins,
    },
  );

  /// Sets how long somebody may watch from now on, for whoever has [seen] how it was. It shows at once, and goes back when
  /// the server does not take it. Throws [ChangedMeanwhile] when somebody else has set it since.
  Future<void> set(ChildTime seen, DayLimit limit) {
    final ChildTime(:id) = seen;
    _wanted[id] = limit;
    _show();
    return _take(() async {
      // Somebody wants something else by now, or has not seen what another one has set.
      if (_wanted[id] != limit) {
        return;
      }

      try {
        await _put(seen, '/$id', {...limit._json, 'offsets': ?_offsets});
      } finally {
        if (_wanted[id] == limit) {
          _wanted.remove(id);
        }
        _show();
      }
    });
  }

  /// Lets somebody take films along on one [device], or on none when that is null. Throws as [set] does.
  Future<void> setDevice(ChildTime seen, AwayDevice? device) =>
      _take(() => _put(seen, '/${seen.id}/device', {'device': device?.id}));

  /// Changes something of somebody, for whoever has [seen] how it was.
  Future<void> _put(ChildTime seen, String path, Map<String, Object?> wish) async {
    try {
      final known = _find(_known, seen.id);
      if (known?._origin != seen._origin) {
        throw const ChangedMeanwhile();
      }

      _receive(await _ask('PUT', path, {...wish, 'rev': known!._rev}), isOwn: true);
    } on RequestRejected catch (error) {
      _wanted.remove(seen.id);
      if (error.statusCode != 409) {
        rethrow;
      }

      _replace(await _fetch());
      throw const ChangedMeanwhile();
    }
  }

  /// Gives somebody so many [minutes] more for today, or takes them back when they are below 0.
  Future<void> give(String id, int minutes) {
    // A line that breaks has it sent again, and it counts once.
    final order = '${_now().microsecondsSinceEpoch}-${_random.nextInt(1 << 30)}';
    return _take(() async {
      _receive(await _ask('POST', '/$id/today', {'more': minutes, 'order': order}), isOwn: false);
    });
  }

  Future<ChildTime> _ask(String method, String path, Map<String, Object?> body) async =>
      ChildTime._read(await _client.send(method, '$_address$path', body: body)) ??
      (throw const FormatException('Nobody'));

  Future<void> _take(Future<void> Function() change) {
    _changes++;
    _open++;
    final turn = _last.then((_) => change()).whenComplete(() => _open--);
    _last = turn.onError<Exception>((_, _) {});
    return turn;
  }

  void _receive(ChildTime child, {required bool isOwn}) {
    _changes++;
    _known = [for (final other in _known) other.id == child.id ? _follow(child, isOwn: isOwn) : other];
    _show();
  }

  void _show() => all.value = [
    for (final child in _known)
      switch (_wanted[child.id]) {
        final DayLimit limit => child._with(limit: limit),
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
