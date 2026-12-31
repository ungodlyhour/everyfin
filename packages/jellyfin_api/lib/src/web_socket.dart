import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'client.dart';

const _connectTimeout = Duration(seconds: 10);

/// Opens the server's event socket from a page.
class WebSocketConnector implements ApiSocketConnector {
  const WebSocketConnector({Duration timeout = _connectTimeout}) : _timeout = timeout;

  final Duration _timeout;

  @override
  Future<ApiSocket> connect(Uri uri, Map<String, String> headers, {Duration? ping}) async {
    // A browser sends no headers of ours with this, so what signs us in goes into the address.
    final token = RegExp('Token="([^"]*)"').firstMatch(headers['Authorization'] ?? '')?[1];
    final address = uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
      queryParameters: token == null ? null : {...uri.queryParametersAll, 'ApiKey': Uri.decodeComponent(token)},
    );
    final web.WebSocket socket;
    try {
      socket = web.WebSocket('$address');
    } on Object catch (error) {
      // From a page that came encrypted, to a server that does not.
      throw ServerUnreachable('$error', wasHeard: false);
    }

    final opened = Completer<void>();
    final line = _WebSocket(socket, onOpen: opened.complete);
    unawaited(
      line._ended.then(
        (_) => opened.isCompleted ? null : opened.completeError(const ServerUnreachable('Did not open')),
      ),
    );
    try {
      await opened.future.timeout(_timeout);
    } on TimeoutException {
      unawaited(line.close());
      throw const ServerUnreachable('No answer in time');
    }
    if (ping != null) {
      final beat = Timer.periodic(ping, (_) => line.send(const <String, Object>{}));
      unawaited(line._ended.whenComplete(beat.cancel));
    }
    return line;
  }
}

class _WebSocket implements ApiSocket {
  _WebSocket(this._socket, {required void Function() onOpen}) {
    _socket
      ..onopen = onOpen.toJS
      ..onmessage = _receive.toJS
      ..onclose = _end.toJS;
  }

  final web.WebSocket _socket;
  final _messages = StreamController<Object?>();
  final _closing = Completer<void>();

  Future<void> get _ended => _closing.future;

  @override
  Stream<Object?> get messages => _messages.stream;

  @override
  void send(Object message) => _socket.send(jsonEncode(message).toJS);

  @override
  Future<void> close() async => _socket.close();

  void _receive(web.MessageEvent event) {
    if (event.data case final data? when data.isA<JSString>()) {
      _messages.add(_decode((data as JSString).toDart));
    }
  }

  void _end() {
    _closing.complete();
    unawaited(_messages.close());
  }

  static Object? _decode(String message) {
    try {
      return jsonDecode(message);
    } on FormatException {
      return null;
    }
  }
}
