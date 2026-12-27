import 'dart:async';

import 'package:cast/cast.dart';

import 'pretended_device.dart';

/// Our own page as far as an app sees it. site/public/cast/ has the real one, and tool/cast_page_words.json what both say.
class PretendedEveryfinPage extends PretendedPage {
  /// It hears nothing before it is up, which takes as long as it [wakes], and never when that is null. [ask] says what is
  /// wrong when it wants something from the server, such as `serverAway`, or null. [onReport] hears what it tells the
  /// server, which takes the [reportTime] to hear of an end.
  PretendedEveryfinPage({
    required this.now,
    required this.ask,
    required this.onReport,
    required this.reportTime,
    Duration? wakes = const Duration(milliseconds: 500),
  }) : super('Everyfin') {
    if (wakes != null) {
      Timer(wakes, () {
        _isUp = true;
        _tell(isWhole: true);
      });
    }
  }

  static const namespace = 'urn:x-cast:org.everyfin.cast';
  static const _tells = Duration(seconds: 5);
  static const _triesAgain = Duration(seconds: 5);

  final DateTime Function() now;
  final String? Function(Json play) ask;
  final void Function(Json play, {required String id, required double at, required bool isOver}) onReport;
  final Duration Function() reportTime;

  /// How long each title takes to move, and how long it is, in seconds.
  Duration loads = const Duration(seconds: 1);
  double length = 40 * 60;

  /// Everything that it was asked, without the greetings and the questions how it is.
  final asked = <Json>[];
  int greetings = 0;

  /// Hears everything and says nothing.
  bool isDeaf = false;

  /// How it speaks. An app that does not know that takes it for silent.
  int version = 2;
  bool _isUp = false;

  /// Counts what Google's player was given. An order for another one it refuses, and what comes while it loads it keeps.
  int session = 0;
  final _kept = <({String sender, Json words})>[];

  /// The order with which somebody has sent what is on.
  Json play = const {};
  List<String> items = const [];
  int index = 0;
  String phase = 'ready';
  String? trouble;
  String? offer;
  double? aim;
  bool isTold = true;
  int phones = 1;
  int audio = 1;
  int subtitle = -1;
  double _place = 0;
  late DateTime _since = now();
  Timer? _next;
  Timer? _beat;
  String? _told;

  double get place =>
      _place + (phase == 'playing' ? now().difference(_since).inMicroseconds / Duration.microsecondsPerSecond : 0);

  @override
  void hear(String sender, String namespace, Json words) {
    if (!_isUp || isDeaf) {
      return;
    }

    if (namespace == mediaNamespace) {
      return _hearPlayer(sender, words);
    }

    switch (words) {
      case {'type': 'hello'}:
        greetings++;
        return _tell(isWhole: true);
      case {'type': 'aim'}:
        aim = (words['at'] as num?)?.toDouble();
      case {'type': 'skip'}:
        offer = null;
        change(phase, at: place + 60);
    }
    asked.add(words);
  }

  void _hearPlayer(String sender, Json words) {
    if (words['type'] != 'GET_STATUS') {
      asked.add(words);
    }
    if (words case {'type': 'LOAD', 'customData': {'items': final List<Object?> items, 'index': final int index}}) {
      _close();
      phase = 'opening';
      play = words;
      this.items = [...items.cast<String>()];
      final tracks = _wishes['tracks']! as Json;
      return _open(index, from: (words['currentTime']! as num).toDouble(), tracks: tracks, number: words['requestId']);
    }

    _take(sender, words);
  }

  void _obey(String sender, Json words) {
    if (words['type'] != 'GET_STATUS' && (!_hasTitle || words['mediaSessionId'] != session)) {
      final refusal = {
        'type': 'INVALID_REQUEST',
        'reason': 'INVALID_MEDIA_SESSION_ID',
        'requestId': words['requestId'],
      };
      return say(mediaNamespace, refusal, to: sender);
    }

    switch (words) {
      case {'type': 'QUEUE_INSERT', 'items': final List<Object?> more, 'customData': {'isNext': final bool isNext}}:
        final ids = [for (final item in more) ((item! as Json)['media']! as Json)['contentId']! as String];
        items.insertAll(isNext ? index + 1 : items.length, ids);
        _tell(isWhole: true);
      case {'type': 'QUEUE_UPDATE', 'jump': final int jump}:
        _open(index + jump);
      case {'type': 'SEEK', 'currentTime': final num at}:
        aim = null;
        offer = null;
        change(phase, at: at.toDouble());
      case {'type': 'PAUSE'}:
        change('paused');
      case {'type': 'PLAY'}:
        change('playing');
      case {'type': 'EDIT_TRACKS_INFO', 'activeTrackIds': final List<Object?> ids}:
        final texts = ids.where((id) => id == 3);
        final tracks = {'audio': ids.contains(2) ? 2 : 1, 'subtitle': texts.isEmpty ? -1 : 3};
        _open(index, from: place, tracks: tracks);
      case {'type': 'STOP'}:
        finish();
    }
    _tellPlayer(number: words['requestId'], to: words['type'] == 'GET_STATUS' ? sender : null);
  }

  void _tellPlayer({Object? number = 0, String? to}) => say(mediaNamespace, {
    'type': 'MEDIA_STATUS',
    'requestId': number,
    'status': [
      if (session > 0)
        {
          'mediaSessionId': session,
          'media': {
            'contentId': '$session',
            'metadata': {'title': 'Film ${items[index]}'},
          },
          'playerState': switch (phase) {
            'playing' => 'PLAYING',
            'paused' => 'PAUSED',
            _ => 'IDLE',
          },
          if (phase == 'opening') 'extendedStatus': {'playerState': 'LOADING'},
        },
    ],
  }, to: to);

  Json get _wishes => play['customData'] as Json? ?? const {};

  void change(String phase, {double? at}) {
    _place = at ?? place;
    _since = now();
    this.phase = phase;
    _beat?.cancel();
    if (phase == 'playing' || phase == 'paused') {
      onReport(play, id: items[index], at: _place, isOver: false);
      _beat = phase == 'playing' ? Timer.periodic(_tells, (_) => _tell()) : null;
    }
    _tell();
    if (phase != 'opening') {
      final orders = [..._kept];
      _kept.clear();
      for (final (:sender, :words) in orders) {
        _take(sender, words);
      }
    }
  }

  /// One of the orders before may have begun another title.
  void _take(String sender, Json words) =>
      phase == 'opening' ? _kept.add((sender: sender, words: words)) : _obey(sender, words);

  void offerToSkip(String? type) {
    offer = type;
    _tell();
  }

  /// The title comes to its end, and the next one begins by itself.
  void endTitle() {
    _place = length;
    _since = now();
    index + 1 < items.length ? _open(index + 1) : finish();
  }

  void finish() {
    _close();
    offer = null;
    change('ready');
  }

  void fail(String trouble) {
    _close();
    this.trouble = trouble;
    change('trouble');
    if (trouble == 'serverAway') {
      _next = Timer(_triesAgain, _tryAgain);
    }
  }

  /// Says nothing before it comes to something.
  void _tryAgain() {
    final last = ask(play);
    last == 'serverAway' ? _next = Timer(_triesAgain, _tryAgain) : _open(index, from: _place);
  }

  void _open(int index, {double from = 0, Json tracks = const {}, Object? number = 0}) {
    _close();
    session++;
    this.index = index;
    offer = null;
    audio = tracks['audio'] as int? ?? 1;
    subtitle = tracks['subtitle'] as int? ?? -1;
    change('opening', at: from);
    _tellPlayer(number: number);
    _next = Timer(loads, () => ask(play) == null ? change('playing') : fail(ask(play)!));
  }

  bool get _hasTitle => const {'playing', 'paused', 'waiting'}.contains(phase);

  void _close() {
    _next?.cancel();
    trouble = null;
    if (_hasTitle) {
      isTold = false;
      final (id, at) = (items[index], place);
      Timer(reportTime(), () {
        onReport(play, id: id, at: at, isOver: true);
        isTold = true;
        _tell();
      });
    }
  }

  void _tell({bool isWhole = false}) {
    if (!_isUp) {
      return;
    }

    final hasTitle = _hasTitle;
    final told = '${_wishes['run']} ${hasTitle ? items[index] : null}';
    final isNew = told != _told;
    _told = told;
    say(namespace, {
      'type': 'state',
      'version': version,
      'run': _wishes['run'],
      'owner': (_wishes['server'] as Json?)?['user'],
      'phase': phase,
      'index': index,
      'trouble': trouble,
      'offer': offer,
      'isTold': isTold,
      'phones': phones,
      if (hasTitle) ...{
        'item': items[index],
        'source': items[index],
        'audio': audio,
        'subtitle': subtitle,
        'end': length,
      },
      'at': phase == 'ready' ? 0 : place,
      if (isWhole || isNew) ...{
        'items': items,
        'streams': [
          if (hasTitle) ...[
            {'Type': 'Audio', 'Index': 1, 'DisplayTitle': 'English'},
            {'Type': 'Audio', 'Index': 2, 'DisplayTitle': 'French'},
            {'Type': 'Subtitle', 'Index': 3, 'DisplayTitle': 'English'},
          ],
        ],
      },
    });
  }

  @override
  void end() {
    _next?.cancel();
    _beat?.cancel();
    _isUp = false;
  }
}
