import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import 'browser_capabilities.dart';
import 'hdr_trial.dart';

/// Has the browser say what it plays. It answers from what it knows of the device, and tries nothing.
class BrowserAbilities {
  BrowserAbilities._(this._answers) {
    _hdrScreens.first.addEventListener('change', ((web.Event _) => unawaited(_askAgain())).toJS);
  }

  static Future<BrowserAbilities> ask() async => BrowserAbilities._(await _ask());

  static Future<BrowserAnswers> _ask() async {
    final element = web.document.createElement('video') as web.HTMLVideoElement;
    final videos = await Future.wait([for (final question in videoQuestions) _plays(question, element)]);
    return (
      videos: {
        for (final (index, question) in videoQuestions.indexed)
          if (videos[index]) question,
      },
      types: {
        for (final type in typeQuestions)
          if (element.canPlayType(type).isNotEmpty) type,
      },
      pieces: {
        for (final type in pieceQuestions)
          if (_comesInPieces(type, element)) type,
      },
      hasHdrScreen: hasHdrScreen,
      convertsHdr: false,
      picksSound: element.has('audioTracks'),
    );
  }

  /// The second is for a browser that shows videos in HDR although the page around them is not.
  static final _hdrScreens = [
    for (final feature in ['dynamic-range', 'video-dynamic-range']) web.window.matchMedia('($feature: high)'),
  ];

  static bool get hasHdrScreen => _hdrScreens.any((screen) => screen.matches);

  BrowserAnswers _answers;

  /// Null until somebody has tried.
  bool? _convertsHdr;

  PlaybackCapabilities get capabilities => _known ??= readBrowser(_answers);
  PlaybackCapabilities? _known;

  /// The window may be on another screen by now.
  Future<void> _askAgain() async => _learn(await _ask());

  void _learn(BrowserAnswers answers) {
    _answers = (
      videos: answers.videos,
      types: answers.types,
      pieces: answers.pieces,
      hasHdrScreen: answers.hasHdrScreen,
      convertsHdr: _convertsHdr ?? false,
      picksSound: answers.picksSound,
    );
    _known = null;
  }

  /// Finds out what nobody can ask for. That takes a moment, so it is for when the app is there.
  Future<void> tryHdr() async {
    _convertsHdr = await convertsHdr();
    _learn(_answers);
  }

  /// What a server sends at most for this size.
  static const _bitrate = 40000000;

  static Future<bool> _plays(VideoQuestion question, web.HTMLVideoElement element) async {
    if (element.canPlayType(question.type).isEmpty) {
      return false;
    }

    try {
      final video = web.VideoConfiguration(
        contentType: question.type,
        width: question.width,
        height: question.height,
        bitrate: _bitrate,
        framerate: question.rate,
      );
      if (question.isHdr) {
        video
          ..hdrMetadataType = 'smpteSt2086'
          ..colorGamut = 'rec2020'
          ..transferFunction = 'pq';
      }
      final info = await web.window.navigator.mediaCapabilities
          .decodingInfo(web.MediaDecodingConfiguration(type: 'file', video: video))
          .toDart;
      return info.supported && info.smooth;
    } on Object {
      // Older ones cannot be asked for more than the kind.
      return !question.isHdr;
    }
  }

  /// What gets no pieces from a script plays them by itself.
  static bool _comesInPieces(String type, web.HTMLVideoElement element) =>
      _pieces?.isTypeSupported(type) ?? element.canPlayType(type).isNotEmpty;

  /// An iPhone has another one than everybody else.
  static final _pieces = _MediaSources._(web.window).best;
}

extension type _MediaSources._(JSObject _) implements JSObject {
  @JS('MediaSource')
  external _MediaSource? get _usual;

  @JS('ManagedMediaSource')
  external _MediaSource? get _managed;

  _MediaSource? get best => _usual ?? _managed;
}

extension type _MediaSource._(JSObject _) implements JSObject {
  external bool isTypeSupported(String type);
}
