import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../digest.dart';
import '../ports.dart';
import 'away_clock.dart';
import 'away_plan.dart';
import 'time_today.dart';

/// The plan and the stretches that have yet to reach the server. The player's own reports change neither.
class AwayTime {
  AwayTime({
    required KeyValueStore store,
    required String accountId,
    required DeviceClock clock,
    required bool Function() isKnown,
    required Logger logger,
  }) : _store = store,
       _key = 'away/$accountId',
       _isKnown = isKnown,
       _clock = AwayClock(clock) {
    final saved = store.read(_key);
    if (saved == null) {
      return;
    }
    try {
      final json = jsonDecode(saved) as Map<String, Object?>;
      if (json.remove('check') != digest(jsonEncode(json))) {
        throw const FormatException('Damaged record');
      }
      if (json case {'plan': final plan, 'clock': final mark, 'watched': final List<Object?> watched}) {
        final restored = AwayClock(clock, kept: mark);
        final grant = plan == null ? null : AwayPlan.read(plan);
        if (grant != null && (!restored.isKnown || restored.now().isBefore(grant.now))) {
          throw const FormatException('Missing clock');
        }
        final parts = watched.map(AwayPlan.readStretch).toList();
        _clock = restored;
        _plan = grant;
        _watched.addAll(parts);
      }
    } on Object catch (error) {
      logger.error('What was watched on this device cannot be read', error);
    }
  }

  static const _address = '/everyfin/api/limits/1/me/away';

  final KeyValueStore _store;
  final String _key;
  final bool Function() _isKnown;
  AwayClock _clock;
  AwayPlan? _plan;
  final _watched = <Stretch>[];
  DateTime? _since;
  Future<Object?>? _asking;
  int _attempt = 0;

  /// Downloads and the open player both hear changes, whichever of them asked.
  void Function({required bool isOther}) onTold = ({required isOther}) {};
  void Function(TimeToday? today) onAnswer = (_) {};
  void Function() onRevoke = () {};

  List<Object> get _report => [
    for (final part in _watched) {'from': part.from.toIso8601String(), 'to': part.to.toIso8601String()},
  ];

  /// False while an older plugin is installed.
  bool canTell = true;

  bool get isPlanned => _plan != null;
  bool get hasUntold => _watched.isNotEmpty;
  Duration? get remaining => _plan?.until.difference(_clock.now());
  Duration? get untilTomorrow {
    final now = _clock.now();
    return _plan?.endOfDay(now).difference(now);
  }

  bool get isAllowed => (remaining ?? Duration.zero) > Duration.zero;

  TimeToday? get today {
    final plan = _plan;
    if (plan == null) {
      return null;
    }
    final now = _clock.now();
    _note(now);
    return now.isBefore(plan.until) ? plan.readAt(now, _watched) : null;
  }

  set playing(bool value) {
    if (value && isAllowed) {
      _since ??= _clock.now();
    } else if (_since != null) {
      keep();
      _since = null;
    }
  }

  /// Each tick, pause and stop, and on either side of a question to the server.
  void keep() {
    if (_since != null) {
      _note(_clock.now());
      _save();
    }
  }

  void _note(DateTime now) {
    if ((_since, _plan) case (final DateTime since, final AwayPlan plan)) {
      if (!now.isAfter(since)) {
        return;
      }
      _since = now;
      final hadSome = hasUntold;
      for (final day in plan.days) {
        if (day.from.isBefore(now) && day.to.isAfter(since)) {
          var from = since.isBefore(day.from) ? day.from : since;
          final to = now.isBefore(day.to) ? now : day.to;
          if (hasUntold && _watched.last.to == from && from != day.from) {
            from = _watched.removeLast().from;
          }
          _watched.add((from: from, to: to));
        }
      }
      if (!hadSome && hasUntold) {
        onTold(isOther: false);
      }
    }
  }

  /// A definite end to the permission also invalidates an answer still on its way.
  void revoke() {
    _attempt++;
    if (_plan != null) {
      playing = false;
      _plan = null;
      _save(leaving: true);
      onTold(isOther: true);
      onRevoke();
    }
  }

  /// One request at a time, across the player and download synchronisation. Only the last caller takes an answer.
  Future<Object?> tell(JellyfinClient client) async {
    final attempt = ++_attempt;
    if (_asking case final Future<Object?> asking) {
      await asking.onError<Exception>((_, _) => null);
    }
    if (attempt != _attempt || !_isKnown()) {
      return null;
    }
    return _asking = _tell(client, attempt).whenComplete(() => _asking = null);
  }

  Future<Object?> _tell(JellyfinClient client, int attempt) async {
    keep();
    final count = _watched.length;
    final end = _watched.lastOrNull?.to;
    final said = await client.send(
      'POST',
      _address,
      body: {'until': _plan?.until.toIso8601String(), 'watched': _report},
    );
    if (attempt != _attempt || !_isKnown()) {
      return null;
    }
    final answer = TimeToday.answer(said);
    if (said is! Map<String, Object?> || !said.containsKey('away')) {
      throw const FormatException('No answer about time');
    }

    final next = said['away'] == null ? null : AwayPlan.read(said['away']);
    final before = isAllowed;
    _note(_clock.now());
    // The last stretch may have grown while the server answered.
    if (end != null && _watched[count - 1].to.isAfter(end)) {
      _watched[count - 1] = (from: end, to: _watched[count - 1].to);
      _watched.removeRange(0, count - 1);
    } else {
      _watched.removeRange(0, count);
    }

    if (next != null) {
      if (!before || _clock.now().isBefore(next.now)) {
        _clock.learn(next.now);
      }
      if (_since != null) {
        _since = _clock.now();
      }
    } else {
      _since = null;
    }
    _plan = next;
    _save();
    onTold(isOther: before != isAllowed);
    onAnswer(answer);
    return said;
  }

  void _save({bool leaving = false}) {
    if (leaving || _isKnown()) {
      if (_plan == null && !hasUntold) {
        if (_store.read(_key) != null) {
          _store.write(_key, null).ignore();
        }
        return;
      }
      final json = {'plan': _plan?.json, 'clock': _clock.json, 'watched': _report};
      json['check'] = digest(jsonEncode(json));
      _store.write(_key, jsonEncode(json)).ignore();
    }
  }
}
