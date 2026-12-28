import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import 'news_loader.dart';
import 'piece_hole.dart';

/// Hears that a video in pieces does not go on, and whether that is because what decodes it gave up.
typedef OnPieceFailure = void Function(PlayerException error, {bool isDecoderLost});

/// A video in pieces, which hls.js fetches and hands to a browser. Of itself only Safari knows what a list of them is.
class PieceStream {
  PieceStream._(
    this._hls,
    this._uri, {
    required NewsLoader? news,
    required void Function() onPiece,
    required OnPieceFailure onFailed,
  }) : _news = news {
    _on<_FailureNews>('hlsError', (news) {
      if (_judge(news) case (final error, :final isDecoderLost)) {
        onFailed(error, isDecoderLost: isDecoderLost);
      }
    });
    _on<_PieceNews>('hlsFragLoading', (news) => _coming = news.frag.stats);
    _on<_PieceNews>('hlsFragLoaded', (news) {
      final stats = news.frag.stats;
      _received += stats.loaded;
      _busy += _count(stats, until: stats.loading.end);
      _coming = null;
    });
    _on<_PieceNews>('hlsFragBuffered', (_) => onPiece());
    _on<_TrackNews>('hlsBufferCodecs', (news) => _sound = _readSound(news) ?? _sound);
    _on<_ListNews>('hlsLevelUpdated', (news) => _list = news.details);
    _on<_ListNews>('hlsLevelLoaded', (news) => _isCutAsListed = _isMadeAnew(news.details));
    if (news == null) {
      _goByThePieces();
    }
  }

  /// Whether a script can hand pieces to this browser. An older iPhone plays a list of them by itself instead.
  static bool get isPossible => web.window.has('MediaSource') || web.window.has('ManagedMediaSource');

  /// Has the browser fetch the script when it has nothing better to do, so that it is there when somebody wants to watch.
  static void fetchSoon() {
    if (isPossible) {
      web.document.head!.append(
        web.HTMLLinkElement()
          ..rel = 'prefetch'
          ..as = 'script'
          ..href = _files.hls,
      );
    }
  }

  static Future<void>? _script;

  /// Completes once the script is there. Throws [PlayerException].
  static Future<void> load() => _script ??= _addScript();

  static Future<void> _addScript() async {
    final done = Completer<void>();
    final script = web.HTMLScriptElement()
      ..src = _files.hls
      ..onload = ((web.Event _) => done.complete()).toJS
      ..onerror = ((JSAny? _) => done.completeError(const PlayerException('The script for pieces did not come'))).toJS;
    web.document.head!.append(script);
    try {
      await done.future;
    } on PlayerException {
      script.remove();
      _script = null;
      rethrow;
    }
  }

  static const _ending = '.m3u8';

  /// Whether there is a list of pieces at [uri].
  static bool isAt(Uri uri) => uri.path.endsWith(_ending) || uri.fragment.endsWith(_ending);

  /// The same place as [address], with a name that says that it is a list.
  static Uri nameList(String address) => Uri.parse('$address#$_ending');

  /// Has [video] show what the list at [uri] has, once it is told to [begin]. [onPiece] hears of each piece that the browser has
  /// taken. One that [isGrowing] is read by way of [relay]. Only after [load].
  static PieceStream open(
    web.HTMLVideoElement video,
    Uri uri, {
    required bool isGrowing,
    required PlaylistRelay relay,
    required void Function() onPiece,
    required OnPieceFailure onFailed,
  }) {
    late final PieceStream stream;
    final settings = _Settings(
      // Otherwise it keeps all that was shown.
      backBufferLength: _keptBehind,
      // It would draw those by itself.
      enableCEA708Captions: false,
      fragLoadPolicy: _patience(tries: 3, isEndless: isGrowing),
      // Whoever opened this knows other ways than to try again.
      manifestLoadPolicy: _patience(tries: 0),
      playlistLoadPolicy: _patience(tries: 3),
      testBandwidth: false,
    );
    final news = isGrowing ? NewsLoader(uri, relay, countKnown: () => stream._list?.fragments.length ?? 0) : null;
    if (news != null) {
      settings.pLoader = news.maker;
    }
    return stream = PieceStream._(_Hls(settings), uri, news: news, onPiece: onPiece, onFailed: onFailed)
      .._hls.attachMedia(video);
  }

  /// Fetches the list, and then the pieces from [start] on, in seconds.
  void begin(double start) {
    _hls.settings.startPosition = start;
    _hls.loadSource('$_uri');
  }

  static const _keptBehind = 30;

  /// A server only answers once it has made what it is asked for.
  static const _longest = Duration(seconds: 60);

  /// One that [isEndless] tries again for as long as there is no way to the server. hls.js itself gives up at once then.
  static JSObject _patience({required int tries, bool isEndless = false}) => JSObject()
    ..['default'] = _Patience(
      errorRetry: _Tries(
        maxNumRetry: tries,
        maxRetryDelayMs: 4000,
        retryDelayMs: 1000,
        shouldRetry: ((JSAny? _, int _, bool _, _Answer? answer, bool isDue) {
          return isDue || (isEndless && answer?.code == 0);
        }).toJS,
      ),
      maxLoadTimeMs: _longest.inMilliseconds * 2,
      maxTimeToFirstByteMs: _longest.inMilliseconds,
      timeoutRetry: _Tries(maxNumRetry: 0, maxRetryDelayMs: 0, retryDelayMs: 0),
    );

  final _Hls _hls;
  final Uri _uri;

  /// Null for a video that does not grow.
  final NewsLoader? _news;
  _PieceStats? _coming;
  int _received = 0;
  double _busy = 0;
  _ListDetails? _list;
  PlayedSound? _sound;

  /// Whether each piece begins where the list says. Its times may count from elsewhere then, as those in MPEG do.
  bool _isCutAsListed = false;

  /// Whether there is no way to the server at the moment, which hls.js is never told of a video that grows.
  bool get isCutOff => _news?.isCutOff ?? false;

  /// How far the list goes, in seconds.
  double get reach => _list?.edge ?? 0;

  /// Every piece of the list, and whether the browser has it.
  Iterable<(Stretch, bool isThere)> get pieces => [
    for (final piece in _list?.fragments.toDart ?? const <_Piece>[])
      (
        (start: piece.start, end: piece.start + piece.duration),
        const {'OK', 'PARTIAL'}.contains(_hls.streamController.tracker.getState(piece)),
      ),
  ];

  PlayedSound? get sound => _sound;

  int get received => _received + (_coming?.loaded ?? 0);

  Duration get busy {
    final coming = _coming;
    final running = coming == null ? 0.0 : _count(coming, until: web.window.performance.now());
    return Duration(microseconds: ((_busy + running) * Duration.microsecondsPerMillisecond).round());
  }

  /// Until the first byte is there, the server is busy and not the line.
  static double _count(_PieceStats stats, {required double until}) =>
      stats.loading.first == 0 ? 0 : max(until - stats.loading.first, 0);

  void _on<T extends JSObject>(String event, void Function(T news) onEvent) =>
      _hls.on(event, ((JSAny? _, JSObject news) => onEvent(news as T)).toJS);

  /// hls.js believes a list about where each piece begins, and moves the times that are in the pieces to fit it. A server
  /// that leaves the picture as it is can only cut where a whole one is, so its pieces begin elsewhere than its list says:
  /// the picture would be many seconds away from the clock, and from the subtitles. The times in the pieces are right. So
  /// this has it take them as they are, and move the pieces instead, as it does by itself with a list that still grows.
  ///
  /// A picture that the server makes anew is cut where the list says. There it may be the times that are off, as they count
  /// from where the file does.
  void _goByThePieces() {
    final reader = _hls.streamController;
    final read = reader['_handleFragmentLoadProgress']! as JSFunction;
    reader['_handleFragmentLoadProgress'] = (_PieceNews news) {
      final details = reader.levels[news.frag.level].details;
      if (_isCutAsListed || news.frag.initSegment == null) {
        return read.callAsFunction(reader, news);
      }

      final isLive = details.live;
      final isKnown = details.isKnown;
      reader.starts[news.frag.cc] = _Start(baseTime: 0, timescale: 1, trackId: 1);
      details
        ..live = true
        ..isKnown = false;
      try {
        return read.callAsFunction(reader, news);
      } finally {
        details
          ..live = isLive
          ..isKnown = isKnown;
      }
    }.toJS;
  }

  /// Servers cut a picture that they make every three seconds, and one that they leave after six or where a whole one is.
  static bool _isMadeAnew(_ListDetails list) {
    final lengths = [for (final piece in list.fragments.toDart) piece.duration];
    return lengths.take(max(lengths.length - 1, 1)).every((length) => length == 3);
  }

  /// What a browser does not take, however often it is asked.
  static const _refusals = {
    'bufferAddCodecError',
    'bufferIncompatibleCodecsError',
    'fragParsingError',
    'manifestIncompatibleCodecsError',
  };
  static const _lists = {'manifestLoadError', 'levelLoadError'};

  static (PlayerException, {bool isDecoderLost})? _judge(_FailureNews news) {
    final (:details, :response) = (details: news.details, response: news.response);
    final reason = '$details ${news.error?.message ?? ''} ${response?.code ?? ''}'.trimRight();
    // Sound that it does not know in MPEG is only worth a warning to it.
    final isSoundLost = details == 'bufferAddCodecError' || (news.error?.message ?? '').startsWith('Unsupported');
    if (isSoundLost || (news.fatal && _refusals.contains(details))) {
      return (PlayerException(reason, isRefusal: true), isDecoderLost: false);
    }
    if (!news.fatal) {
      return null;
    }

    final isEmpty = _lists.contains(details) && (response?.code ?? 0) >= 400;
    return (isEmpty ? StreamRefused(reason) : PlayerException(reason), isDecoderLost: details == 'bufferAppendError');
  }

  static PlayedSound? _readSound(_TrackNews news) {
    final sound = news.audio;
    final codecs = (sound ?? news.audiovideo)?.codec;
    if (codecs == null) {
      return null;
    }

    final codec = codecs.split(',').map((name) => _nameSound(name.trim())).nonNulls.firstOrNull;
    return codec == null && sound == null
        ? null
        : (codec: codec, channels: sound?.metadata?.channelCount, sampleRate: null);
  }

  /// As servers write it.
  static String? _nameSound(String codec) => switch (codec.toLowerCase().split('.')) {
    // MP3 goes without a name in some browsers.
    ['' || 'mp3'] || ['mp4a', '40', '34'] || ['mp4a', '69' || '6b'] => 'mp3',
    ['mp4a', ...] => 'aac',
    ['ac-3'] => 'ac3',
    ['ec-3'] => 'eac3',
    [final name && ('opus' || 'flac' || 'alac')] => name,
    _ => null,
  };

  void close() => _hls.destroy();
}

@JS('everyfinFiles')
external _Files get _files;

/// What tool/pack_web.py says where things are.
extension type _Files._(JSObject _) implements JSObject {
  external String get hls;
}

@JS('Hls')
extension type _Hls._(JSObject _) implements JSObject {
  external _Hls(_Settings settings);
  @JS('config')
  external _Settings get settings;
  external _Reader get streamController;
  external void loadSource(String uri);
  external void attachMedia(web.HTMLMediaElement video);
  external void on(String event, JSFunction onEvent);
  external void destroy();
}

extension type _Settings._(JSObject _) implements JSObject {
  external factory _Settings({
    int backBufferLength,
    bool enableCEA708Captions,
    JSObject fragLoadPolicy,
    JSObject manifestLoadPolicy,
    JSObject playlistLoadPolicy,
    bool testBandwidth,
  });

  external set startPosition(double start);

  external set pLoader(JSFunction maker);
}

extension type _Patience._(JSObject _) implements JSObject {
  external factory _Patience({_Tries errorRetry, int maxLoadTimeMs, int maxTimeToFirstByteMs, _Tries timeoutRetry});
}

extension type _Tries._(JSObject _) implements JSObject {
  external factory _Tries({int maxNumRetry, int maxRetryDelayMs, int retryDelayMs, JSFunction shouldRetry});
}

/// The part that reads pieces. These names are its own, so another version of hls.js may have others. The tests of a real
/// browser would tell.
extension type _Reader._(JSObject _) implements JSObject {
  external JSArray<_Level> get levels;
  @JS('initPTS')
  external JSArray<_Start> get starts;
  @JS('fragmentTracker')
  external _Tracker get tracker;
}

extension type _Tracker._(JSObject _) implements JSObject {
  external String getState(_Piece piece);
}

extension type _Level._(JSObject _) implements JSObject {
  external _ListDetails get details;
}

extension type _ListDetails._(JSObject _) implements JSObject {
  external bool live;
  @JS('PTSKnown')
  external bool isKnown;
  external double get edge;
  external JSArray<_Piece> get fragments;
}

extension type _Start._(JSObject _) implements JSObject {
  external factory _Start({int baseTime, int timescale, int trackId});
}

extension type _ListNews._(JSObject _) implements JSObject {
  external _ListDetails get details;
}

extension type _PieceNews._(JSObject _) implements JSObject {
  external _Piece get frag;
}

extension type _Piece._(JSObject _) implements JSObject {
  external int get level;
  external double get start;
  external double get duration;

  /// Which run of times it belongs to.
  external int get cc;
  external JSObject? get initSegment;
  external _PieceStats get stats;
}

extension type _PieceStats._(JSObject _) implements JSObject {
  external int get loaded;
  external _LoadingTimes get loading;
}

extension type _LoadingTimes._(JSObject _) implements JSObject {
  external double get first;
  external double get end;
}

extension type _TrackNews._(JSObject _) implements JSObject {
  external _Track? get audio;
  external _Track? get audiovideo;
}

extension type _Track._(JSObject _) implements JSObject {
  external String? get codec;
  external _TrackFacts? get metadata;
}

extension type _TrackFacts._(JSObject _) implements JSObject {
  external int? get channelCount;
}

extension type _FailureNews._(JSObject _) implements JSObject {
  external String get details;
  external bool get fatal;
  external _Error? get error;
  external _Answer? get response;
}

extension type _Error._(JSObject _) implements JSObject {
  external String? get message;
}

extension type _Answer._(JSObject _) implements JSObject {
  external int? get code;
}
