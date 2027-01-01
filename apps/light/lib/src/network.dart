import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:jellyfin_api/web.dart';
import 'package:web/web.dart' as web;

@JS('Date.parse')
external double _date(String value);

/// To our meeting point. Nobody at home can bring a letter to a page.
class WebLetterBoxes implements LetterBoxes {
  const WebLetterBoxes();

  @override
  Future<LetterBox> open(String name, {required LetterReader onLetter}) async =>
      throw const LetterBoxFailed('A page has none');

  @override
  Future<Uint8List?> deliver(Uri address, Uint8List letter) async {
    final xhr = web.XMLHttpRequest();
    final done = Completer<void>();
    try {
      xhr
        ..open('POST', '$address')
        ..responseType = 'arraybuffer'
        ..onloadend = ((web.Event _) => done.complete()).toJS
        ..send(letter.toJS);
      await done.future;
    } on Object {
      return null;
    }
    return switch (xhr.status) {
      200 => (xhr.response as JSArrayBuffer?)?.toDart.asUint8List(),
      204 => Uint8List(0),
      _ => null,
    };
  }
}

class NetworkRequests implements ApiTransport, FileReader {
  NetworkRequests(this.clock);

  final AppClock clock;

  Future<web.XMLHttpRequest> _ask(ApiRequest request, {int? limit, bool parting = false}) async {
    final xhr = web.XMLHttpRequest();
    final done = Completer<void>();
    var tooLarge = false;
    try {
      xhr.open(request.method, request.uri.toString(), !parting);
      if (!parting) {
        xhr.responseType = 'arraybuffer';
        // Only the eventual answer says which tuner to give back, even after Back.
        if (!request.uri.path.endsWith('/PlaybackInfo')) xhr.timeout = 30000;
      }
      request.headers.forEach((name, value) => xhr.setRequestHeader(name, value));
      final (type, text) = switch (request.body) {
        null => (null, null),
        PlainText(:final type, :final text) => (type, text),
        final Object body => ('application/json; charset=utf-8', jsonEncode(body)),
      };
      if (type != null) xhr.setRequestHeader('Content-Type', type);
      if (limit != null) {
        xhr.onprogress = ((web.ProgressEvent event) {
          if (xhr.status == 200 && (event.total > limit || event.loaded > limit)) {
            tooLarge = true;
            xhr.abort();
          }
        }).toJS;
      }
      if (!parting) xhr.onloadend = ((web.Event event) => done.complete()).toJS;
      xhr.send(text?.toJS);
      if (!parting) await done.future;
    } on Object {
      throw const ServerUnreachable('Request failed');
    }
    if (tooLarge) throw const FileTooLarge();
    if (xhr.status == 0) throw const ServerUnreachable('No answer');
    if (xhr.getResponseHeader('Date') case final String value) {
      final date = _date(value);
      if (date.isFinite) clock.learn(DateTime.fromMillisecondsSinceEpoch(date.round(), isUtc: true));
    }
    return xhr;
  }

  Uint8List _bytes(web.XMLHttpRequest xhr) => (xhr.response as JSArrayBuffer?)?.toDart.asUint8List() ?? Uint8List(0);

  final _reports = WebTransport();

  @override
  Future<ApiResponse> send(ApiRequest request) {
    if (!WebTransport.isPlaybackReport(request)) return _send(request);
    if (!PageEnd.instance.isGone) return WebTransport.waitWhileThere(_send(request));
    // Chromium 69 refuses keepalive with Authorization and drops ordinary
    // requests on unload. Only here, once the page is gone, send synchronously.
    if (!web.window.navigator.userAgent.contains('Chrome/69.')) return _reports.send(request);
    return _ask(request, parting: true).then((xhr) => ApiResponse(xhr.status));
  }

  Future<ApiResponse> _send(ApiRequest request) async {
    final xhr = await _ask(request);
    final bytes = _bytes(xhr);
    final type = xhr.getResponseHeader('Content-Type')?.split(';').first.trim().toLowerCase();
    return ApiResponse(
      xhr.status,
      bytes.isNotEmpty && (type?.endsWith('json') ?? false) ? decodeBody(bytes, statusCode: xhr.status) : null,
      xhr.responseURL.isEmpty || xhr.responseURL == request.uri.toString() ? null : Uri.parse(xhr.responseURL),
      const {},
      type,
    );
  }

  @override
  bool isHere(Uri uri) => false;

  @override
  Future<FilePart> read(
    Uri uri, {
    required String authorization,
    required int start,
    required int end,
    int wholeLimit = wholeFileLimit,
  }) async {
    Future<web.XMLHttpRequest> ask([Map<String, String> range = const {}]) => _ask(
      ApiRequest(method: 'GET', uri: uri, headers: {'Authorization': authorization, ...range}),
      limit: wholeLimit,
    );
    FilePart readWhole(web.XMLHttpRequest xhr) {
      if (xhr.status != 200) throw ApiException.fromStatus(xhr.status, uri.path);
      final bytes = _bytes(xhr);
      if (bytes.length > wholeLimit) throw const FileTooLarge();
      return FilePart(bytes: bytes, start: 0, total: bytes.length);
    }

    final xhr = await ask({'Range': 'bytes=$start-${end - 1}'});
    if (xhr.status == 416 && start == 0) return FilePart(bytes: Uint8List(0), start: 0, total: 0);
    if (xhr.status != 206) return readWhole(xhr);
    final range = RegExp(r'bytes (\d+)-\d+/(\d+)').firstMatch(xhr.getResponseHeader('Content-Range') ?? '');
    if (range != null) return FilePart(bytes: _bytes(xhr), start: int.parse(range[1]!), total: int.parse(range[2]!));
    final total = start > 0 && _lengths.containsKey(uri) ? _lengths[uri] : await _findLength(uri, authorization);
    return total == null ? readWhole(await ask()) : FilePart(bytes: _bytes(xhr), start: start, total: total);
  }

  /// How long the files are whose parts do not say so.
  final _lengths = <Uri, int>{};

  /// A server at another address has to allow that the page sees which part it is. The length of a whole file it always
  /// sees, unless the server does not know that itself.
  Future<int?> _findLength(Uri uri, String authorization) async {
    final xhr = web.XMLHttpRequest();
    final length = Completer<int?>();
    void look() {
      if (length.isCompleted || xhr.readyState < web.XMLHttpRequest.HEADERS_RECEIVED) return;
      length.complete(xhr.status == 200 ? int.tryParse(xhr.getResponseHeader('Content-Length') ?? '') : null);
      xhr.abort();
    }

    xhr
      ..open('GET', '$uri')
      ..timeout = 30000
      ..setRequestHeader('Authorization', authorization)
      ..onreadystatechange = ((web.Event _) => look()).toJS
      ..send();
    final found = await length.future;
    if (found != null) _lengths[uri] = found;
    return found;
  }
}
