import 'dart:async';
import 'dart:convert';

import '../ports.dart';
import 'open_streams.dart';
import 'planner.dart';

/// Remembers which channel the server keeps open for somebody on this device. The app may end at any moment without giving
/// it back, and then the next start has to know. Only for a store that no other copy of the app has open, or what that one
/// watches would seem to be left over.
class KeptChannel {
  KeptChannel({
    required KeyValueStore store,
    required String accountId,
    required this.userId,
    required OpenStreams streams,
    required bool Function() isKnown,
    required Logger logger,
  }) : _store = store,
       _key = '$accountId/open_channel',
       _streams = streams,
       _isKnown = isKnown,
       _logger = logger;

  final KeyValueStore _store;
  final String _key;
  final String userId;

  /// What this run of the app has opened, whoever it was for, it gives back by itself.
  final OpenStreams _streams;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;
  final Logger _logger;

  /// Null when there is none, or what is there makes no sense.
  OpenChannel? read() => switch (_decode()) {
    {
      'liveStreamId': final String liveStreamId,
      'playSessionId': final String? playSessionId,
      'sourceId': final String? sourceId,
      'isConverted': final bool isConverted,
    } =>
      (liveStreamId: liveStreamId, playSessionId: playSessionId, sourceId: sourceId, isConverted: isConverted),
    _ => null,
  };

  Object? _decode() {
    final text = _store.read(_key);
    try {
      return text == null ? null : jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  static String _encode(OpenChannel channel, {required bool isGoingBack}) {
    final (:liveStreamId, :playSessionId, :sourceId, :isConverted) = channel;
    return jsonEncode({
      'liveStreamId': liveStreamId,
      'playSessionId': playSessionId,
      'sourceId': sourceId,
      'isConverted': isConverted,
      'isGoingBack': isGoingBack,
    });
  }

  /// What an earlier run of the app has left open.
  OpenChannel? readLeft() => switch (read()) {
    final left? when !_streams.channels.contains(left) => left,
    _ => null,
  };

  /// Nobody has to wait for this. An app that ends sooner is one that the next start does not know of.
  void keep(OpenChannel channel) {
    _streams.channels.add(channel);
    _note(channel);
  }

  /// The server surely did not hear that [channel] goes back. Another one may be open by now.
  void putBack(OpenChannel channel) => read() == null ? _note(channel) : null;

  void _note(OpenChannel channel) => _isKnown() ? unawaited(_write(_encode(channel, isGoingBack: false))) : null;

  /// The server has [channel] back soon, with this app or without it. This is written down before the server hears of it, or
  /// the next start might give it back once more.
  Future<void> leave(OpenChannel channel) async {
    if (channel == read()) {
      await _write(_encode(channel, isGoingBack: true));
    }
  }

  /// Whether the server has what is written down back by itself, so that nobody may give it back any more.
  bool get isGoingBack => switch (_decode()) {
    {'isGoingBack': final bool isGoingBack} => isGoingBack,
    _ => false,
  };

  /// The server no longer keeps [channel] for this device. Another one may be open by now.
  void strike(OpenChannel channel) => channel == read() ? unawaited(_write(null)) : null;

  Future<void> _write(String? text) => _store
      .write(_key, text)
      .onError<Exception>((error, stack) => _logger.error('The open channel was not written down', error, stack));
}
