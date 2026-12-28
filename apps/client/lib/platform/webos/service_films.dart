import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import '../../constants.dart';
import 'film_plane.dart';
import 'player_library.dart';
import 'tv_services.dart';

/// Films by the media service of an LG TV, which plays those of its browser as well: an address and the name of a window go in over the
/// bus, and events come out. What it takes and says is in its open version (https://github.com/webosose/umediaserver), and in what LG's
/// open browser does with it (`media/neva/webos` in https://github.com/webosose/chromium120).
class ServiceFilms implements Films {
  ServiceFilms(this._services, {required String appId, FilmPlane? plane})
    : _client = 'com.webos.media.client.$appId',
      _plane = plane {
    plane?.onRefused = _onRefused;
  }

  static const _service = 'com.webos.media';

  /// A film that is told to go counts as gone this long after the answer, also where the TV never says so.
  static const _lastWord = Duration(seconds: 3);

  /// The program around the app waits no longer than this for any answer (`bus.cc`).
  static const _longestLoad = Duration(minutes: 1);

  final TvServices _services;

  /// Where a TV with webOS 4 shows them. All others do that by themselves.
  final FilmPlane? _plane;

  /// Only who is called like this may ask for a film. The service has one for each name, and ends it when that begins another or no
  /// longer listens. So each place has a name of its own.
  final String _client;

  final _films = <int, _Film>{};

  /// The film that each place was to have last. Until the service has answered that, nobody knows which one a question is about.
  final _loads = <int, Future<void>>{};
  late final FilmTold _tell;

  @override
  void listen(FilmTold onTold) => _tell = onTold;

  @override
  void ask(int number, FilmCall call, {required int place, String text = '', String options = '', int value = 0}) {
    Future<void> answer() => _answer(number, place, () => _do(call, place, text: text, options: options, value: value));
    if (call == FilmCall.position) {
      // That is known here, whatever the TV is busy with.
      unawaited(Future.microtask(answer));
      return;
    }

    final answered = (_loads[place] ?? Future<void>.value()).then((_) => answer());
    if (call == FilmCall.load) {
      _loads[place] = answered;
    }
  }

  /// From 0 to 1, of the [film] that has this name. False where it is none of these.
  bool changeVolume(String film, double volume) {
    final place = _films.keys.where((place) => _films[place]!.id == film).firstOrNull;
    if (place != null) {
      unawaited(_put(place, 'setVolume', {'mediaId': film, 'volume': (volume * 100).round()}));
    }
    return place != null;
  }

  Future<void> _answer(int number, int place, FutureOr<int> Function() act) async {
    final watch = Stopwatch()..start();
    try {
      final value = await act();
      _tell(place, number, value, watch.elapsed, null);
    } on _No catch (no) {
      _tell(place, number, no.kind, watch.elapsed, no.reason);
    }
  }

  FutureOr<int> _do(FilmCall call, int place, {required String text, required String options, required int value}) =>
      switch (call) {
        FilmCall.take => 0,
        FilmCall.load => _load(place, address: text, options: options),
        FilmCall.position => _find(place).position.inMilliseconds,
        FilmCall.play => _ask(place, 'play'),
        FilmCall.pause => _pause(place),
        FilmCall.seek => _ask(place, 'seek', {'position': value}),
        FilmCall.speed => _setSpeed(place, value / 1000),
        FilmCall.sound => _chooseSound(place, value),
        FilmCall.unload => _unload(place),
      };

  _Film _find(int place) => _films[place] ?? (throw const _No('There is no film'));

  Future<int> _load(int place, {required String address, required String options}) async {
    final how = jsonDecode(options) as TvAnswer;
    if (_plane?.isOpen ?? false) {
      // Somebody's TV with webOS 4 took a film that came with this, and never fetched it.
      how.remove('mediaTransportType');
    }
    final answer = await _put(
      place,
      'load',
      {'uri': address, 'type': 'media', 'payload': how},
      // Whoever asked gives up sooner. But a film that comes late has to go as well, and nobody can name it before this answer.
      limit: _longestLoad,
    );
    final id = answer?['mediaId'];
    if (answer == null || answer['returnValue'] == false || id is! String) {
      // The bus has a no of its own for who may not ask, and what comes from the service itself names a film.
      final isBarred = answer != null && answer.containsKey('errorCode') && !answer.containsKey('mediaId');
      throw _No(_readReason(answer), kind: isBarred ? FilmAnswer.tooOld : FilmAnswer.refused);
    }

    final film = _films[place] = _Film(id);
    film.onHangUp = _services.hear(
      '$_service/subscribe',
      {'mediaId': id},
      name: _name(place),
      onAnswer: (event) => _onEvent(place, film, event),
    );
    // LG's browser says so for each film that it shows. The service gives its decoders to those in sight first.
    unawaited(_put(place, 'notifyForeground', {'connectionId': id}));
    return 0;
  }

  /// Until the answer comes, another film may have the place.
  Future<int> _pause(int place) async {
    final film = _find(place);
    await _ask(place, 'pause');
    film.stand();
    return 0;
  }

  Future<int> _setSpeed(int place, double speed) async {
    final film = _find(place);
    await _ask(place, 'setPlayRate', {'playRate': speed, 'audioOutput': true});
    film.speed = speed;
    return 0;
  }

  Future<int> _chooseSound(int place, int number) async {
    final film = _find(place);
    if (number == film.sound) {
      return 0;
    }

    // With two sounds in AAC and two in Vorbis, somebody's TV with webOS 5.6 listed them in turn.
    if (number > 0 && film.sounds.toSet().length > 1) {
      throw const _No('With several kinds of sound, the TV has an order of its own');
    }

    await _ask(place, 'selectTrack', {'type': 'audio', 'index': number});
    film.sound = number;
    return 0;
  }

  Future<int> _unload(int place) async {
    final film = _films[place];
    if (film == null) {
      return FilmAnswer.nothingThere;
    }

    film.isLeaving = true;
    _plane?.leave(film.id);
    final answer = await _put(place, 'unload', {'mediaId': film.id});
    final isRefused = answer == null || answer['returnValue'] == false;
    if (isRefused && (answer?.containsKey('mediaId') ?? false)) {
      // It comes from the service itself, whose one reason in the open version is that it knows no such film.
      _forget(place, film);
      return FilmAnswer.nothingThere;
    }

    if (isRefused) {
      // Otherwise it would play on, and nobody could stop it. The service also ends the film of who no longer listens.
      film.hangUp();
    }

    // It may have said so already.
    if (_films[place] == film) {
      film.farewell = Timer(
        _lastWord,
        () => _onEvent(place, film, {
          'unloadCompleted': {'mediaId': film.id},
        }),
      );
    }
    if (isRefused) {
      throw _No(_readReason(answer));
    }

    return 0;
  }

  Future<int> _ask(int place, String what, [TvAnswer how = const {}]) async {
    final answer = await _put(place, what, {'mediaId': _find(place).id, ...how});
    if (answer == null || answer['returnValue'] == false) {
      throw _No(_readReason(answer));
    }

    return 0;
  }

  Future<TvAnswer?> _put(int place, String what, TvAnswer question, {Duration limit = filmCallLimit}) =>
      _services.put('$_service/$what', question, name: _name(place), limit: limit);

  String _name(int place) => '$_client.$place';

  static String _readReason(TvAnswer? answer) =>
      answer == null ? 'No answer' : '${answer['errorText']} (${answer['errorCode']})';

  void _onEvent(int place, _Film film, TvAnswer event) {
    if (_films[place] != film) {
      return;
    }

    film.hear(event);
    if (!film.isLeaving) {
      _plane?.hear(film.id, event);
    }
    if (event.containsKey('unloadCompleted')) {
      _forget(place, film);
    } else if (event.containsKey('loadCompleted')) {
      // The app draws them itself, and a TV with webOS 25 was seen drawing those in the file.
      unawaited(_put(place, 'setSubtitleEnable', {'mediaId': film.id, 'enable': false}));
    }

    final isDeaf = event['returnValue'] == false;
    _tell(
      place,
      0,
      0,
      Duration.zero,
      jsonEncode(
        isDeaf
            ? {
                'error': {'errorCode': event['errorCode'], 'errorText': event['errorText']},
              }
            : event,
      ),
    );
  }

  void _onRefused(String name) {
    for (final MapEntry(key: place, value: film) in _films.entries.where((entry) => entry.value.id == name).toList()) {
      _onEvent(place, film, {
        'error': {'errorCode': 0, 'errorText': 'It has no plane for the film'},
      });
    }
  }

  void _forget(int place, _Film film) {
    _films.remove(place);
    film.farewell?.cancel();
    film.hangUp();
  }
}

/// A film that the service has.
class _Film {
  _Film(this.id);

  /// The service names a time five times a second on the TVs that somebody has looked at. After this without one it may stand still.
  static const _longestSilence = Duration(seconds: 1);

  final String id;

  VoidCallback? onHangUp;
  Timer? farewell;

  /// It was told to go. What it says until then is no longer for the plane, which may have another one.
  bool isLeaving = false;

  /// Which kind each sound is, in the order of the TV, and the number of the one that plays.
  List<Object?> sounds = const [];
  int? sound;

  double _speed = 1;
  bool _isPlaying = false;
  bool _isWaiting = false;

  /// The last time that it said, or 0 before the first one. It may not have begun where it was told to.
  Duration _place = Duration.zero;
  final _since = Stopwatch()..start();

  /// Nobody can ask the service where a film is. So this goes on from the last time that it said.
  Duration get position {
    final span = _since.elapsed < _longestSilence ? _since.elapsed : _longestSilence;
    return _isPlaying && !_isWaiting ? _place + span * _speed : _place;
  }

  set speed(double speed) {
    _settle(position);
    _speed = speed;
  }

  /// Ends what the service says of it, once.
  void hangUp() {
    onHangUp?.call();
    onHangUp = null;
  }

  /// It was told to, and will not go any further.
  void stand() {
    _settle(position);
    _isPlaying = false;
  }

  void hear(TvAnswer event) {
    switch (event) {
      case {'currentTime': {'currentTime': final num time} || final num time}:
        _settle(Duration(milliseconds: time.toInt()));
      case {'playing': _}:
        _settle(position);
        _isPlaying = true;
      case {'paused': _} || {'endOfStream': _}:
        stand();
      case {'bufferingStart': _}:
        _settle(position);
        _isWaiting = true;
      case {'bufferingEnd': _}:
        _settle(position);
        _isWaiting = false;
      case {'sourceInfo': {'programInfo': [{'audioTrackInfo': final List<Object?> tracks}, ...]}}:
        sounds = [for (final track in tracks) (track as Map<Object?, Object?>?)?['codec']];
      case {'audioInfo': {'track': final num track}}:
        sound = track.toInt();
    }
  }

  void _settle(Duration place) {
    _place = place;
    _since.reset();
  }
}

class _No implements Exception {
  const _No(this.reason, {this.kind = FilmAnswer.refused});

  final String reason;

  /// One of [FilmAnswer].
  final int kind;
}

/// The TV's own library where it has all that this app needs, as from webOS 26 on, and its media service where not. That shows with the
/// first film. With [isServiceWanted] it is the service in any case, for trying that.
class FilmsOfTv implements Films {
  FilmsOfTv({required Films library, required Films service, required Logger logger, bool isServiceWanted = false})
    : _library = library,
      _service = service,
      _logger = logger,
      _lack = isServiceWanted ? 'The library was not asked' : null;

  final Films _library;
  final Films _service;
  final Logger _logger;
  late final FilmTold _tell;

  /// Why the library is of no use here. Null as long as it may be.
  String? _lack;

  /// The windows for which places were asked for, and which the library has yet to give.
  final _windows = <int, String>{};

  @override
  void listen(FilmTold onTold) {
    _tell = onTold;
    _library.listen(_onLibraryTold);
    _service.listen(_onServiceTold);
  }

  @override
  void ask(int number, FilmCall call, {required int place, String text = '', String options = '', int value = 0}) {
    if (_lack != null) {
      return _service.ask(number, call, place: place, text: text, options: options, value: value);
    }

    if (call == FilmCall.take) {
      _windows[number] = text;
    }
    _library.ask(number, call, place: place, text: text, options: options, value: value);
  }

  void _onLibraryTold(int place, int number, int value, Duration took, String? text) {
    final window = _windows.remove(number);
    if (window == null || (value != FilmAnswer.missing && value != FilmAnswer.tooOld)) {
      return _tell(place, number, value, took, text);
    }

    if (_lack == null) {
      _logger.debug('Films go to the media service of the TV: ${_lack = text}');
    }
    _service.ask(number, FilmCall.take, place: place, text: window);
  }

  void _onServiceTold(int place, int number, int value, Duration took, String? text) =>
      _tell(place, number, value, took, value == FilmAnswer.tooOld ? '$_lack. $text' : text);
}
