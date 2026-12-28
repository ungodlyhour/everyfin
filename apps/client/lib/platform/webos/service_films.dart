import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

import '../../constants.dart';
import 'player_library.dart';
import 'tv_services.dart';

/// Films by the media service of an LG TV, which plays those of its browser as well: an address and the name of a window go in over the
/// bus, and events come out. What it takes and says is in its open version (https://github.com/webosose/umediaserver), and in what LG's
/// open browser does with it (`media/neva/webos` in https://github.com/webosose/chromium120).
class ServiceFilms implements Films {
  ServiceFilms(this._services, {required String appId, required Logger logger})
    : _client = 'com.webos.media.client.$appId',
      _logger = logger;

  static const _service = 'com.webos.media';

  /// A film that is on its way out counts as gone after this, also where the TV never says so.
  static const _lastWord = Duration(seconds: 3);

  final TvServices _services;
  final Logger _logger;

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
    } on Object catch (error) {
      // Whatever it was, what comes after a load has to get its turn, or the place is lost.
      _tell(place, number, FilmAnswer.refused, watch.elapsed, '$error');
    }
  }

  FutureOr<int> _do(FilmCall call, int place, {required String text, required String options, required int value}) =>
      switch (call) {
        FilmCall.take => 0,
        FilmCall.load => _load(place, address: text, options: options),
        FilmCall.position => _find(place).position.inMilliseconds,
        FilmCall.play => _ask(place, _find(place), 'play'),
        FilmCall.pause => _pause(place),
        FilmCall.seek => _ask(place, _find(place), 'seek', {'position': value}),
        FilmCall.speed => _setSpeed(place, value / 1000),
        FilmCall.sound => _chooseSound(place, value),
        FilmCall.unload => _unload(place),
      };

  _Film _find(int place) => _films[place] ?? (throw const _No('There is no film'));

  Future<int> _load(int place, {required String address, required String options}) async {
    final answer = await _put(
      place,
      'load',
      {'uri': address, 'type': 'media', 'payload': jsonDecode(options)},
      // Whoever asked gives up sooner. But a film that comes late has to go as well, and nobody can name it before this answer. Until then
      // nobody else gets the place.
      limit: null,
    );
    final id = answer?['mediaId'];
    if (answer == null || answer['returnValue'] == false || id is! String) {
      // The bus has a no of its own for who may not ask, and what comes from the service itself names a film.
      final isBarred = answer != null && answer.containsKey('errorCode') && !answer.containsKey('mediaId');
      throw _No(_readReason(answer), kind: isBarred ? FilmAnswer.tooOld : FilmAnswer.refused);
    }

    final film = _films[place] = _Film(id);
    film.hangUp = _services.hear(
      '$_service/subscribe',
      {'mediaId': id},
      name: _name(place),
      onAnswer: (event) => _onEvent(place, film, event),
    );
    // LG's browser says so for each film that it shows. The service gives its decoders to those in sight first.
    unawaited(_put(place, 'notifyForeground', {'connectionId': id}));
    return 0;
  }

  Future<int> _pause(int place) async {
    // Once the TV answers, there may be another one in this place.
    final film = _find(place);
    await _ask(place, film, 'pause');
    film.stand();
    return 0;
  }

  Future<int> _setSpeed(int place, double speed) async {
    final film = _find(place);
    await _ask(place, film, 'setPlayRate', {'playRate': speed, 'audioOutput': true});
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

    await _ask(place, film, 'selectTrack', {'type': 'audio', 'index': number});
    film.sound = number;
    return 0;
  }

  Future<int> _unload(int place) async {
    final film = _films[place];
    if (film == null) {
      return FilmAnswer.nothingThere;
    }

    final question = {'mediaId': film.id};
    final answer = await _put(place, 'unload', question);
    if (_films[place] != film) {
      // It has said so already, and there may be another one in this place.
      return 0;
    }

    if (answer?['returnValue'] == true || _isUnknown(film, answer)) {
      _onLeaving(place, film, answer);
      return 0;
    }

    // The service also ends a film that nobody listens to any more, and one whose place gets another. It hears of the first before this
    // second question, so with an answer to that, whichever it is and however late, the film is on its way out.
    final reason = withoutSecrets(_readReason(answer));
    _logger.debug('The TV did not let film $place go, so nobody listens to it any more: $reason');
    film.stopHearing();
    unawaited(_put(place, 'unload', question, limit: null).then((answer) => _onLeaving(place, film, answer)));
    return 0;
  }

  /// The [answer] to who told it to go. It may have said already that it is gone.
  void _onLeaving(int place, _Film film, TvAnswer? answer) {
    if (_films[place] != film) {
      return;
    }

    film.farewell = Timer(
      _isUnknown(film, answer) ? Duration.zero : _lastWord,
      () => _onEvent(place, film, {
        'unloadCompleted': {'mediaId': film.id},
      }),
    );
  }

  /// The service names the film also in a no, and its one reason for that, in the open version, is that it knows no such film. The bus
  /// names none when it says no in its place.
  static bool _isUnknown(_Film film, TvAnswer? answer) =>
      answer?['returnValue'] == false && answer?['mediaId'] == film.id;

  Future<int> _ask(int place, _Film film, String what, [TvAnswer how = const {}]) async {
    final answer = await _put(place, what, {'mediaId': film.id, ...how});
    if (answer == null || answer['returnValue'] == false) {
      throw _No(_readReason(answer));
    }

    return 0;
  }

  Future<TvAnswer?> _put(int place, String what, TvAnswer question, {Duration? limit = filmCallLimit}) =>
      _services.put('$_service/$what', question, name: _name(place), limit: limit);

  String _name(int place) => '$_client.$place';

  static String _readReason(TvAnswer? answer) =>
      answer == null ? 'No answer' : '${answer['errorText']} (${answer['errorCode']})';

  void _onEvent(int place, _Film film, TvAnswer event) {
    if (_films[place] != film) {
      return;
    }

    film.hear(event);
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

  void _forget(int place, _Film film) {
    _films.remove(place);
    film.farewell?.cancel();
    film.stopHearing();
  }
}

/// A film that the service has.
class _Film {
  _Film(this.id);

  /// The service names a time five times a second on the TVs that somebody has looked at. After this without one it may stand still.
  static const _longestSilence = Duration(seconds: 1);

  final String id;

  /// Ends what the service says of it.
  VoidCallback? hangUp;
  Timer? farewell;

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

  void stopHearing() {
    hangUp?.call();
    hangUp = null;
  }

  set speed(double speed) {
    _settle(position);
    _speed = speed;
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
        sounds = [for (final track in tracks) track is Map<Object?, Object?> ? track['codec'] : null];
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
