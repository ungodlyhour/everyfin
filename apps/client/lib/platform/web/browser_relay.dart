import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:web/web.dart' as web;

import 'fetch.dart';
import 'piece_stream.dart';

/// Reads lists and pieces by way of the browser. A page has no address where anybody could ask it, but it can give one to what
/// it holds, for itself alone.
class BrowserRelay implements PlaylistRelay {
  static const _patience = Duration(seconds: 60);

  /// What the player may open now.
  String? _list;

  /// The list that grows which was read last. As a channel begins, the app and the player want the same at once, and a server
  /// that is asked twice while it makes the first pieces may make them twice.
  ({Uri uri, Future<String> text, Stopwatch age})? _news;
  static const _newsAge = Duration(seconds: 1);

  @override
  Future<String> read(Uri uri, {Duration limit = playlistLimit}) {
    if (!isGrowingList(uri)) {
      return _readText(uri, limit: limit);
    }
    if (_news case (uri: final known, :final text, :final age) when known == uri && age.elapsed < _newsAge) {
      return text;
    }

    final (text, age) = (_readText(uri, limit: limit), Stopwatch());
    _news = (uri: uri, text: text, age: age);
    // It gets old only once it is there.
    text.whenComplete(age.start).ignore();
    return text;
  }

  Future<String> _readText(Uri uri, {required Duration limit}) async {
    final (:status, :text) = await _ask(uri, limit: limit, (response) async {
      final (:ok, :status) = (ok: response.ok, status: response.status);
      return (status: status, text: ok ? (await response.text().toDart).toDart : null);
    });
    return text ?? (throw StreamRefused('The server answered $status'));
  }

  @override
  Future<String?> readFrom(Uri uri, int from) => _ask(uri, range: '$from-', (response) async {
    if (response.status == _isPart) {
      return (await response.text().toDart).toDart;
    }

    await _drop(response);
    return null;
  });

  @override
  Future<int?> getSize(Uri uri) async {
    final (isPart, total) = await _ask(uri, range: '0-0', (response) async {
      await _drop(response);
      return (response.status == _isPart, response.headers.get('Content-Range')?.split('/').last);
    });
    // A server at another address has to allow that the page sees that. How long a whole file is, it always sees.
    return isPart && total == null
        ? _ask(uri, (response) async {
            await _drop(response);
            return int.tryParse(response.headers.get('Content-Length') ?? '');
          })
        : int.tryParse(total ?? '');
  }

  static const _isPart = 206;

  /// What is on its way may be large.
  static Future<void> _drop(web.Response response) async => await response.body?.cancel().toDart;

  static Future<T> _ask<T>(
    Uri uri,
    Future<T> Function(web.Response response) read, {
    Duration limit = playlistLimit,
    String? range,
  }) async {
    try {
      return await fetchInPage(
        uri,
        patience: limit,
        headers: {if (range != null) 'Range': 'bytes=$range'},
        cache: 'no-store',
        read: (response, _) => read(response),
      );
    } on ServerUnreachable catch (error) {
      throw PlayerException('The server does not answer: ${error.reason}');
    }
  }

  @override
  Future<PieceAhead> fetch(Uri uri) async => _PieceHere(uri);

  /// It is written once, because players here find by themselves what is new in one that grows.
  @override
  Future<Uri> offer(Future<String> Function() list) async {
    final address = web.URL.createObjectURL(web.Blob([(await list()).toJS].toJS));
    hangUp();
    return PieceStream.nameList(_list = address);
  }

  @override
  Future<Uri> offerQualities(List<int> bitrates, Future<String?> Function(int bitrate) read) =>
      throw UnsupportedError('No browser is asked to choose among qualities');

  /// What a player has read by then stays with it.
  @override
  void hangUp() {
    if (_list case final String list) {
      web.URL.revokeObjectURL(list);
      _list = null;
    }
  }
}

/// A piece in the memory of the browser. Until all of it is there, a player gets it from the server.
class _PieceHere implements PieceAhead {
  _PieceHere(this._uri) {
    whole = _read()..ignore();
  }

  final Uri _uri;
  Uri? _here;

  @override
  late final Future<void> whole;

  @override
  int received = 0;

  bool _isDropped = false;

  @override
  Uri get address => _here ?? _uri;

  Future<void> _read() async {
    final parts = <JSUint8Array>[];
    try {
      await fetchInPage(
        _uri,
        patience: BrowserRelay._patience,
        read: (response, onBytes) async {
          if (!response.ok) {
            throw ServerUnreachable('${response.status} for a piece');
          }

          await readParts(response, (part) {
            onBytes();
            received += part.toDart.length;
            _isDropped ? throw const ServerUnreachable('Nobody wants it any more') : parts.add(part);
          });
        },
      );
    } on ServerUnreachable catch (error) {
      throw PlayerException('A piece did not come: ${error.reason}');
    }
    if (!_isDropped) {
      _here = Uri.parse(web.URL.createObjectURL(web.Blob(parts.toJS)));
    }
  }

  @override
  void drop() {
    _isDropped = true;
    if (_here case final Uri here) {
      web.URL.revokeObjectURL('$here');
      _here = null;
    }
  }
}
