import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'client.dart';
import 'json.dart';
import 'page_end.dart';

const _responseTimeout = Duration(seconds: 30);

/// A browser drops everything on its way when the computer comes to another network, if only one for containers or a VPN.
/// After this long it has settled.
const _settling = Duration(milliseconds: 300);

/// What a browser still sends for a page that is gone may have 64 kB, headers included.
const _partingBytes = 32 * 1024;

/// Where the server hears of what plays, and has back what it made or opened for that.
const _reports = ['/Sessions/Playing', '/Videos/ActiveEncodings', '/LiveStreams/Close'];

/// `Date.parse` knows how servers write the time, and Dart does so only with dart:io.
@JS('Date.parse')
external double _parseDate(String date);

class WebTransport implements ApiTransport {
  WebTransport({Duration responseTimeout = _responseTimeout, this.onDate}) : _patience = responseTimeout;

  final Duration _patience;

  /// Told with every answer what time it is on the server, unless the browser keeps that to itself. It does so for servers at
  /// another address than the page.
  final void Function(DateTime date)? onDate;

  static bool isPlaybackReport(ApiRequest request) => _reports.any(request.uri.path.contains);

  @override
  Future<ApiResponse> send(ApiRequest request) async {
    // The server may examine a channel for many minutes before it answers, see `IoTransport`.
    final isOpening = request.uri.path.endsWith('/PlaybackInfo');
    final ending = web.AbortController();
    final end = isOpening ? null : Timer(_patience, () => ending.abort());
    try {
      final answer = _sendAgain(request, ending.signal);
      return await (isPlaybackReport(request) ? waitWhileThere(answer) : answer);
    } on FormatException {
      rethrow;
    } on Object catch (error) {
      // A browser does not say what went wrong: nobody there, a certificate it does not know, or a server that lets no page
      // of another address ask.
      throw ServerUnreachable(ending.signal.aborted ? 'No answer in time' : '$error');
    } finally {
      end?.cancel();
    }
  }

  /// What a page still has to tell of what played when it goes is often more than one thing, each after the answer to the one
  /// before. No answer reaches it any more, so from then on what was sent counts as heard. Only of that, as it does no harm in
  /// another order: a title that is put back into a list has to come after it was taken out, and whoever closes the page while
  /// hundreds of titles are being deleted does not want the rest deleted at once.
  static Future<ApiResponse> waitWhileThere(Future<ApiResponse> answer) {
    const heard = ApiResponse(204);
    if (PageEnd.instance.isGone) {
      answer.ignore();
      return Future.value(heard);
    }

    final gone = Completer<ApiResponse>();
    final ends = PageEnd.instance.ends.listen((_) => gone.complete(heard));
    return Future.any([answer, gone.future]).whenComplete(ends.cancel);
  }

  /// Once more when it was a question, which can be asked twice.
  Future<ApiResponse> _sendAgain(ApiRequest request, web.AbortSignal signal) async {
    try {
      return await _send(request, signal);
    } on Object {
      if (request.method != 'GET' || signal.aborted) {
        rethrow;
      }
    }

    await Future<void>.delayed(_settling);
    return _send(request, signal);
  }

  Future<ApiResponse> _send(ApiRequest request, web.AbortSignal signal) async {
    final (type, body) = switch (request.body) {
      null => (null, null),
      PlainText(:final type, :final text) => (type, text),
      final Object body => ('application/json; charset=utf-8', jsonEncode(body)),
    };
    final headers = web.Headers();
    request.headers.forEach((name, value) => headers.set(name, value));
    if (type != null) {
      headers.set('Content-Type', type);
    }
    final response = await web.window
        .fetch(
          '${request.uri}'.toJS,
          web.RequestInit(
            method: request.method,
            headers: headers,
            body: body?.toJS,
            signal: signal,
            // What the server says is about this moment and this person.
            cache: 'no-store',
            // So that the server hears where somebody stopped who closes the page.
            keepalive: request.method != 'GET' && (body?.length ?? 0) < _partingBytes,
          ),
        )
        .toDart;
    if (_readDate(response.headers) case final DateTime date) {
      onDate?.call(date);
    }
    final onBytes = response.ok ? request.onBytes : null;
    final bytes = onBytes == null
        ? (await response.arrayBuffer().toDart).toDart.asUint8List()
        : await _drain(response, onBytes);
    final mimeType = response.headers.get('Content-Type')?.split(';').first.trim().toLowerCase();
    return ApiResponse(
      response.status,
      bytes.isEmpty || !(mimeType?.endsWith('json') ?? false) ? null : decodeBody(bytes, statusCode: response.status),
      response.redirected ? Uri.parse(response.url) : null,
      // No page may see those.
      const {},
      mimeType,
    );
  }

  static Future<Uint8List> _drain(web.Response response, bool Function(int count) onBytes) async {
    final reader = response.body?.getReader() as web.ReadableStreamDefaultReader?;
    while (reader != null) {
      final piece = await reader.read().toDart;
      if (piece.done || onBytes((piece.value! as JSUint8Array).toDart.length)) {
        // Hangs up, so that no more comes.
        await reader.cancel().toDart;
        break;
      }
    }
    return Uint8List(0);
  }

  static DateTime? _readDate(web.Headers headers) => switch (headers.get('Date')) {
    final String date when _parseDate(date).isFinite => DateTime.fromMillisecondsSinceEpoch(
      _parseDate(date).round(),
      isUtc: true,
    ),
    _ => null,
  };
}
