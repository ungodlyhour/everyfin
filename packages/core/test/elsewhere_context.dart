import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'fakes.dart';
import 'queue_player_test.dart' show TestContext, newItem;

const lengthElsewhere = Duration(minutes: 20);
const leftAt = Duration(minutes: 8);
const furtherAt = Duration(minutes: 14);

/// Notes what it is told as Jellyfin does, from this device and from others.
class Notes {
  Notes(
    this._server, {
    this.isBefore12 = false,
    this.hasVersions = false,
    this.least = 0.05,
    this.most = 0.9,
    this.length = lengthElsewhere,
  }) {
    _server.answers.addAll({
      'POST /Sessions/Playing': (ApiRequest request) => _hear(request, isStart: true),
      'POST /Sessions/Playing/Progress': _hear,
      'POST /Sessions/Playing/Stopped': _hear,
      'GET /Items': (ApiRequest request) => {
        'Items': [for (final id in request.uri.queryParametersAll['ids']!.expand((ids) => ids.split(','))) itemOf(id)],
      },
      'GET /Sessions': () => [
        {
          ...own,
          if (_onHere case final String id) 'NowPlayingItem': {'Id': id},
        },
        ...others,
      ],
      'GET /Users/Me': (ApiRequest _) => _say(const {'Id': 'p'}, isHeld: false),
      'GET /System/Info/Public': (ApiRequest _) =>
          _say({'Id': 'x', 'Version': isBefore12 ? '10.11.11' : '12.4.0'}, isHeld: false),
    });
    for (final id in ['e1', 'e2', 'e3', 'v2']) {
      _server.answers['GET /UserItems/$id/UserData'] = (ApiRequest _) => _say(of(id));
      _server.answers['POST /UserPlayedItems/$id'] = () {
        finish(id);
        return of(id);
      };
    }
    for (final id in ['e1', 'e2', 'e3']) {
      _server.answers['GET /Items/$id'] = (ApiRequest _) => _say(itemOf(id), isHeld: false);
      final info = _server.answers['POST /Items/$id/PlaybackInfo'];
      _server.answers['POST /Items/$id/PlaybackInfo'] = (ApiRequest _) => _say(info, isHeld: false);
    }
  }

  final FakeServer _server;

  /// This device as the server knows it, and what else it knows to be signed in.
  Map<String, Object?> own = const {'DeviceId': 'test', 'UserId': 'p'};
  List<Map<String, Object?>> others = const [];

  /// What begins is no longer watched then, and the server counts on while something plays.
  final bool isBefore12;

  /// Since version 12 each version has a note of its own.
  final bool hasVersions;

  /// What its owner has chosen.
  final double least;
  final double most;
  Duration length;
  final _notes = <String, Map<String, Object?>>{};

  /// What it takes this device to have on.
  String? _onHere;
  var _day = DateTime.utc(2026);

  /// Whether nobody gets through to it.
  bool isOff = false;

  /// What it says about its notes is on its way until then.
  Completer<void>? held;

  Object? _say(Object? answer, {bool isHeld = true}) {
    _checkLine();
    return !isHeld ? answer : held?.future.then((_) => answer) ?? answer;
  }

  void _checkLine() => isOff ? throw const ServerUnreachable('off') : null;

  Map<String, Object?> of(String id) =>
      _notes[id] ??= {'ItemId': id, 'Key': 'key-$id', 'PlaybackPositionTicks': 0, 'Played': false, 'PlayCount': 0};

  Map<String, Object?> itemOf(String id) => {...newItem(id), 'RunTimeTicks': length.inTicks, 'UserData': of(id)};

  /// Where the server has somebody in it, in minutes, and whether that is watched.
  (int, bool) at(String id) => ((of(id)['PlaybackPositionTicks']! as int).ticks.inMinutes, of(id)['Played']! as bool);

  Object? _hear(ApiRequest request, {bool isStart = false}) {
    _checkLine();
    final body = request.body! as Map<String, Object?>;
    final itemId = body['ItemId'] as String?;
    _onHere = request.uri.path.endsWith('/Stopped') ? null : itemId ?? _onHere;
    if (itemId == null || body['Failed'] == true) {
      return null;
    }

    final id = hasVersions ? body['MediaSourceId'] as String? ?? itemId : itemId;
    if (isStart) {
      begin(id);
    } else {
      goOn(id, (body['PositionTicks']! as int).ticks);
    }
    return null;
  }

  void begin(String id) =>
      _change(id, {if (isBefore12) 'Played': false, 'PlayCount': (of(id)['PlayCount']! as int) + 1});

  /// Someone begins it on another device and gets to [place].
  void note(String id, Duration place) {
    begin(id);
    goOn(id, place);
  }

  /// A report of something that was begun before.
  void goOn(String id, Duration place) {
    final share = place.inMilliseconds / length.inMilliseconds;
    _change(id, {
      'PlaybackPositionTicks': share < least || share > most ? 0 : place.inTicks,
      if (share > most) 'Played': true,
    });
  }

  void _change(String id, Map<String, Object?> facts) {
    _day = _day.add(const Duration(minutes: 1));
    _notes[id] = {...of(id), ...facts, 'LastPlayedDate': _day.toIso8601String()};
  }

  /// Before version 12 the server counts on by itself from the last place that it heard of while something plays. It does so
  /// for up to ten minutes, until it notices that nobody says anything any more.
  void countOn(String id, Duration silence) => goOn(id, (of(id)['PlaybackPositionTicks']! as int).ticks + silence);

  void finish(String id) => note(id, length);

  /// Taken out of what to go on with.
  void forget(String id) => _notes[id] = {...of(id), 'PlaybackPositionTicks': 0, 'Played': false};
}

extension ElsewhereContext on TestContext {
  Playback get playback => sut.playback;

  Duration get place => playback.position.value;

  /// Watches the first of three episodes until [place], and then the TV goes off.
  Future<void> leave({Duration place = leftAt}) async {
    await watch(place: place);
    await turnOff();
  }

  Future<void> watch({Duration place = leftAt, String id = 'e1'}) async {
    final items = await ['e1', 'e2', 'e3'].map(library.getItem).wait;
    await sut.playAll(items, start: items.indexWhere((item) => item.id == id));
    await playUpTo(const Duration(seconds: 1));
    await wait(const Duration(seconds: 11));
    await playUpTo(place);
  }

  Future<void> turnOff() async {
    await sut.suspend();
    await pumpEventQueue();
    server.requests.clear();
  }

  Future<void> turnOn() async {
    now = now.add(const Duration(hours: 2));
    sut.resume();
    await sut.showAgain();
    await pumpEventQueue();
  }

  int get starts => server.to('/Sessions/Playing').length;

  PlaybackPhase get on => playback.state.value.phase;

  Iterable<Map<String, Object?>> told(String what) =>
      server.to('/Sessions/Playing$what').map((request) => request.body! as Map<String, Object?>);
}

LibraryChange marked(String id) => LibraryChange.marked({id});

/// The same person, on another device.
Map<String, Object?> elsewhere({
  String userId = 'p',
  String itemId = 'e1',
  bool isPaused = false,
  DateTime? pausedAt,
}) => {
  'DeviceId': 'bedroom',
  'UserId': userId,
  'NowPlayingItem': {'Id': itemId},
  'PlayState': {'IsPaused': isPaused},
  'LastPausedDate': ?pausedAt?.toIso8601String(),
};
