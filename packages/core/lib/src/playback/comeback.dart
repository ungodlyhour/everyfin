import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import '../ports.dart';
import 'elsewhere.dart';
import 'playback.dart';
import 'queue_player.dart';

/// What someone left halfway, and what was lined up around it.
class Halfway {
  const Halfway({
    required this.itemIds,
    required this.index,
    this.partId,
    required this.position,
    this.tracks = const TrackChoice(),
    this.trace,
  });

  factory Halfway.fromJson(Map<String, Object?> json) => Halfway(
    itemIds: (json['items']! as List<Object?>).cast(),
    index: json['index']! as int,
    partId: json['part'] as String?,
    position: Duration(milliseconds: json['position']! as int),
    tracks: TrackChoice(
      sourceId: json['source'] as String?,
      audioIndex: json['audio'] as int?,
      subtitleIndex: json['subtitle'] as int?,
      secondSubtitleIndex: json['secondSubtitle'] as int?,
    ),
    trace: switch (json['trace']) {
      final Map<String, Object?> trace => TitleTrace.fromJson(trace),
      _ => null,
    },
  );

  /// A film in several files counts once.
  final List<String> itemIds;

  /// Which of [itemIds] was on.
  final int index;

  /// The file of it that was on, for a film in several files. Null for the first.
  final String? partId;
  final Duration position;
  final TrackChoice tracks;

  /// What the server was to have of it once it had heard of the end. Null where it keeps no place, or did not know better.
  final TitleTrace? trace;

  Map<String, Object?> toJson() => {
    'items': itemIds,
    'index': index,
    'part': ?partId,
    'position': position.inMilliseconds,
    'source': ?tracks.sourceId,
    'audio': ?tracks.audioIndex,
    'subtitle': ?tracks.subtitleIndex,
    'secondSubtitle': ?tracks.secondSubtitleIndex,
    'trace': ?trace?.toJson(),
  };
}

/// Keeps what someone leaves halfway while the app is out of sight, because the device may end it there. Whoever comes
/// back finds that again, as if the app had only been away.
class Comeback {
  Comeback({
    required KeyValueStore store,
    required String accountId,
    required QueuePlayer player,
    required Logger logger,
    DateTime Function() now = DateTime.now,
  }) : _store = store,
       _accountId = accountId,
       _player = player,
       _logger = logger,
       _now = now;

  /// One for everyone here, so that it goes when somebody else comes first.
  static const _key = 'left_halfway';

  final KeyValueStore _store;
  final String _accountId;
  final QueuePlayer _player;
  final Logger _logger;
  final DateTime Function() _now;

  /// What is still to come back, because the server was not there at the start. The [request] is the last one by then.
  ({String kept, int request, DateTime since})? _late;

  /// Goes up whenever the app goes out of sight or is back.
  int _turns = 0;

  /// The app is out of sight from now on.
  Future<void> leave() async {
    final turn = ++_turns;
    await (_isUnwanted ? _clear() : null);
    await _keep();
    // By then the server has heard of the end, and has said what it makes of that.
    await _player.followElsewhere();
    if (turn == _turns) {
      await _keep();
    }
  }

  Future<void> _keep() async {
    if (_player.halfway case final Halfway halfway) {
      await _store.write(_key, jsonEncode({'account': _accountId, ...halfway.toJson()}));
    }
  }

  /// The app is in sight again, and still knows what was on.
  Future<void> comeBack() => Future.wait([if (_late == null || _isUnwanted) forget(), _player.showAgain()]);

  /// Someone starts the app who had closed it.
  Future<void> forget() {
    _turns++;
    return _clear();
  }

  Future<void> _clear() async {
    _late = null;
    if (_store.read(_key) != null) {
      await _store.write(_key, null);
    }
  }

  /// Somebody has gone on to another page. What is still to come back would only cover that.
  void letGo() => _late == null ? null : unawaited(forget());

  /// The device ended the app in the meantime.
  Future<void> startAgain() => _goBack(_store.read(_key), since: _now());

  /// The server is there.
  Future<void> tryAgain() async {
    if (_late case (:final kept, request: _, :final since)) {
      await _goBack(_isUnwanted ? null : kept, since: since);
    }
  }

  /// Whether nobody waits any more for what is still to come back: something else was on since, or it took too long.
  bool get _isUnwanted => switch (_late) {
    (kept: _, :final request, :final since) =>
      request != _player.requests || _now().difference(since) > comebackPatience,
    null => false,
  };

  Future<void> _goBack(String? kept, {required DateTime since}) async {
    try {
      await Future.wait([forget(), if (kept != null) _bringBack(kept, since: since)]);
    } on Object catch (error, stack) {
      // It is a favour, and no reason to show anything but the first page.
      _logger.error('Could not go back to what was on', error, stack);
    }
  }

  Future<void> _bringBack(String kept, {required DateTime since}) async {
    final json = jsonDecode(kept) as Map<String, Object?>;
    if (json['account'] != _accountId) {
      return;
    }

    final back = _player.bringBack(Halfway.fromJson(json));
    final request = _player.requests;
    try {
      await back;
    } on ServerUnreachable catch (error) {
      _logger.debug('What was on waits for the server: $error');
      if (request == _player.requests) {
        _late = (kept: kept, request: request, since: since);
        await _store.write(_key, kept);
      }
    }
  }
}
