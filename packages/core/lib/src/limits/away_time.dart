import 'dart:convert';
import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../ports.dart';
import '../wide_numbers.dart';
import 'away_clock.dart';
import 'away_plan.dart';
import 'time_today.dart';

/// How long somebody has watched on each day, by its date.
typedef _Times = Map<String, Duration>;

/// What somebody whose time is limited watches on this device while the server does not hear of it. That is only for the one
/// device on which an administrator lets them take films along, and nothing here happens on any other.
///
/// The server has said how much is left of each of the days to come ([AwayPlan]). From that this counts on, by itself and
/// through every end of the app. As soon as the server is there again, it hears how much it was on which day.
class AwayTime {
  AwayTime({
    required KeyValueStore store,
    required String accountId,
    required DeviceClock clock,
    required bool Function() isKnown,
    required Logger logger,
  }) : _store = store,
       _planKey = '$accountId/away_plan',
       _countKey = '$accountId/away_count',
       _device = clock,
       _isKnown = isKnown,
       _logger = logger;

  static const _address = '/everyfin/api/limits/1/me/away';

  final KeyValueStore _store;
  final String _planKey;
  final String _countKey;
  final DeviceClock _device;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;
  final Logger _logger;
  late AwayPlan? _plan = AwayPlan.read(_load(_planKey));
  late final Map<String, Object?> _kept = switch (_load(_countKey)) {
    final Map<String, Object?> kept => kept,
    _ => const {},
  };

  /// Under which the server knows what this counts. What it is told is all of a day each time, so it counts once.
  late String _name = switch (_kept['name']) {
    final String name => name,
    _ => _newName(),
  };
  late final AwayClock _clock = AwayClock(_device, kept: _kept['clock']);

  /// What the server has to hear, and what of that it has.
  late final _Times _away = _readTimes(_kept['away']);
  late final _Times _told = _readTimes(_kept['told']);

  /// What it has counted by itself since the plan was made.
  late final _Times _heard = _readTimes(_kept['heard']);

  /// Since the last word of the player that the server has heard. When it hears the next one soon enough, it has counted this
  /// by itself, and otherwise it takes the player for one that was switched off.
  late final _Times _open = _readTimes(_kept['open']);

  /// When that word was heard, if something played then. Null when nothing did.
  late DateTime? _heardAt = switch (_kept['heardAt']) {
    final int at => DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    _ => null,
  };
  Duration _unsaved = Duration.zero;

  /// Hears each answer of the server, and whether that has changed what [isAllowed] says.
  void Function({required bool isOther}) onTold = ({required isOther}) {};

  /// Whether the server has heard the last word of the player.
  bool get isHeard => _isHeard;
  bool _isHeard = false;

  static String _newName() {
    final random = Random.secure();
    return [for (var at = 0; at < 4; at++) random.nextInt(wordSpan).toRadixString(16).padLeft(8, '0')].join();
  }

  Object? _load(String key) {
    try {
      return jsonDecode(_store.read(key) ?? 'null');
    } on FormatException catch (error) {
      // Then the server has to be asked again, as on a device that was just chosen.
      _logger.error('What was watched away from the server cannot be read', error);
      return null;
    }
  }

  static _Times _readTimes(Object? json) => {
    if (json case final Map<String, Object?> days)
      for (final MapEntry(key: day, value: time) in days.entries)
        if (time is int) day: Duration(milliseconds: time),
  };

  static Map<String, int> _writeTimes(_Times times) => {
    for (final MapEntry(key: day, value: time) in times.entries) day: time.inMilliseconds,
  };

  static void _add(_Times times, String day, Duration time) => times[day] = (times[day] ?? Duration.zero) + time;

  static void _move(_Times from, _Times to) {
    for (final MapEntry(key: day, value: time) in from.entries) {
      _add(to, day, time);
    }
    from.clear();
  }

  /// Whether the server has let this device count by itself, also when that is over by now.
  bool get isPlanned => _plan != null;

  /// Whether somebody may take films along on this device, and watch them here without the server. The server has to have said
  /// so, and not too long ago.
  bool get isAllowed => switch (_plan) {
    final AwayPlan plan => _clock.now().isBefore(plan.until),
    null => false,
  };

  /// How it stands as far as this device knows. Null where it does not count by itself.
  TimeToday? get today => isAllowed ? _plan!.readAt(_clock.now(), used: _countUsed) : null;

  Duration _countUsed(AwayDay day) {
    Duration of(_Times times) => times[day.day] ?? Duration.zero;
    final untold = of(_away) - day.counted;
    return of(_heard) + of(_open) + (untold.isNegative ? Duration.zero : untold);
  }

  /// Whether the server has to hear of something.
  bool get hasUntold => _away.entries.any((entry) => entry.value > (_told[entry.key] ?? Duration.zero));

  /// So much was watched just now. [isFromHere] says whether it was a film on this device, as the server counts by itself what
  /// comes from there.
  void pass(Duration watched, {required bool isFromHere}) {
    if (_plan case final AwayPlan plan when watched > Duration.zero) {
      _add(isFromHere ? _open : _heard, plan.dayAt(_clock.now()).day, watched);
      _unsaved += watched;
      if (_unsaved >= awaySaveInterval) {
        _save();
      }
    }
  }

  /// The player had something to say of a film on this device. [isHeard] is whether the server has heard it, and [isPlaying]
  /// whether it goes on.
  void note({required bool isHeard, required bool isPlaying}) {
    if (_plan == null) {
      return;
    }

    final now = _clock.now();
    final isCounted = _heardAt != null && now.difference(_heardAt!).abs() < serverPatience;
    if (isHeard) {
      _move(_open, isCounted ? _heard : _away);
      _heardAt = isPlaying ? now : null;
    } else if (!isCounted) {
      _move(_open, _away);
    }
    _isHeard = isHeard;
    _save();
  }

  /// Tells the server what it has missed, and hears by what this goes on. Returns what it says of today. Throws
  /// [ApiException].
  Future<Object?> tell(JellyfinClient client) async {
    _settle();
    final before = isAllowed;
    final told = {..._away};
    final said = await client.send(
      'POST',
      _address,
      body: {
        'name': _name,
        'days': {
          for (final MapEntry(key: day, value: time) in told.entries)
            day: time.inMilliseconds / Duration.millisecondsPerSecond,
        },
      },
    );
    _told
      ..clear()
      ..addAll(told);
    _receive(AwayPlan.read(said is Map<String, Object?> ? said['away'] : null));
    onTold(isOther: isAllowed != before);
    return said;
  }

  /// What nobody has said more of since the app was ended has not been counted by the server either.
  void _settle() {
    if (_heardAt case final DateTime at when _clock.now().difference(at).abs() >= serverPatience) {
      _move(_open, _away);
      _heardAt = null;
    }
  }

  void _receive(AwayPlan? plan) {
    _heard.clear();
    if (plan == null) {
      if (_plan == null) {
        return;
      }

      // It knows everything, and begins anew when this device is chosen once more.
      _name = _newName();
      for (final times in [_away, _told, _open]) {
        times.clear();
      }
      _heardAt = null;
    } else {
      _clock.learn(plan.now);
      for (final times in [_away, _told]) {
        times.removeWhere((day, _) => day.compareTo(plan.days.first.day) < 0);
      }
    }
    _plan = plan;
    if (_isKnown()) {
      _store.write(_planKey, plan == null ? null : jsonEncode(plan.json)).ignore();
    }
    _save();
  }

  void _save() {
    _unsaved = Duration.zero;
    if (!_isKnown()) {
      return;
    }

    _clock.keep();
    final kept = {
      'name': _name,
      'clock': ?_clock.json,
      'away': _writeTimes(_away),
      'told': _writeTimes(_told),
      'heard': _writeTimes(_heard),
      'open': _writeTimes(_open),
      'heardAt': ?_heardAt?.millisecondsSinceEpoch,
    };
    _store.write(_countKey, _plan == null ? null : jsonEncode(kept)).ignore();
  }
}
