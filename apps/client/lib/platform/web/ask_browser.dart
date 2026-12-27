import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import 'browser_capabilities.dart';

/// Has the browser say what it plays. It answers from what it knows of the device, and tries nothing.
class BrowserAbilities {
  BrowserAbilities._(this.answers) : capabilities = readBrowser(answers);

  static Future<BrowserAbilities> ask() async {
    final element = web.document.createElement('video') as web.HTMLVideoElement;
    final videos = await Future.wait([for (final question in videoQuestions) _plays(question, element)]);
    return BrowserAbilities._((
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
          if (_comesInPieces(type)) type,
      },
      hasHdrScreen: web.window.matchMedia('(dynamic-range: high)').matches,
    ));
  }

  final BrowserAnswers answers;
  final PlaybackCapabilities capabilities;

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

  static bool _comesInPieces(String type) => _pieces?.isTypeSupported(type) ?? false;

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
