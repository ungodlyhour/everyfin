import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

/// Gives GrowingSession the server's timeline. AVPlay reads the original list itself,
/// so an address private to the page (such as a blob URL) must never reach it.
class AvLists implements PlaylistRelay {
  final _reading = <web.AbortController>{};

  Future<String?> _read(Uri uri, Duration limit, {int? from}) async {
    final stop = web.AbortController();
    _reading.add(stop);
    final timer = Timer(limit, () => stop.abort());
    try {
      final headers = web.Headers();
      if (from != null) headers.set('Range', 'bytes=$from-');
      final response = await web.window
          .fetch(uri.toString().toJS, web.RequestInit(cache: 'no-store', headers: headers, signal: stop.signal))
          .toDart;
      if (from != null && response.status != 206) return null;
      if (!response.ok) throw StreamRefused('HTTP ${response.status}');
      return (await response.text().toDart).toDart;
    } on PlayerException {
      rethrow;
    } on Object {
      throw const PlayerException('Playlist unavailable');
    } finally {
      timer.cancel();
      stop.abort();
      _reading.remove(stop);
    }
  }

  @override
  Future<String> read(Uri uri, {Duration limit = playlistLimit}) async => (await _read(uri, limit))!;

  @override
  Future<String?> readFrom(Uri uri, int from) => _read(uri, playlistLimit, from: from);

  @override
  void hangUp() {
    for (final request in _reading) {
      request.abort();
    }
  }

  @override
  Future<int?> getSize(Uri uri) async => null;
  @override
  Future<PieceAhead> fetch(Uri uri) async => throw const PlayerException('No prefetch');
  @override
  Future<Uri> offer(Future<String> Function() list) async => throw const PlayerException('No local playlist');
  @override
  Future<Uri> offerQualities(List<int> bitrates, Future<String?> Function(int bitrate) read) async =>
      throw const PlayerException('No local playlist');
}
