import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:stream_channel/stream_channel.dart';

/// Runs beside a test in a browser, which cannot be a server itself. Says its port, and then whatever it was asked.
Future<void> hybridMain(StreamChannel<Object?> channel) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final lines = <WebSocket>[];
  channel.sink.add('${server.port}');
  // Whatever the test says comes out of the lines, and "hang up" ends them.
  final orders = channel.stream.listen((order) async {
    for (final line in lines) {
      order == 'hang up' ? await line.close() : line.add(order);
    }
  });
  await for (final request in server.takeWhile((request) => request.uri.path != '/end')) {
    unawaited(_answer(request, channel, lines));
  }
  await orders.cancel();
}

/// Those who have lost an answer half way. The next one comes.
final _lost = <StreamChannel<Object?>>{};

Future<void> _answer(HttpRequest request, StreamChannel<Object?> channel, List<WebSocket> lines) async {
  final response = request.response;
  if (WebSocketTransformer.isUpgradeRequest(request)) {
    if (request.uri.path == '/refused') {
      response.statusCode = HttpStatus.forbidden;
      return response.close();
    }

    final line = await WebSocketTransformer.upgrade(request);
    channel.sink.add('${request.uri}');
    lines.add(line);
    return line.listen((message) => channel.sink.add(message)).asFuture<void>();
  }

  response.headers
    ..add('Access-Control-Allow-Origin', '*')
    ..add('Access-Control-Allow-Headers', '*, Authorization')
    ..add('Access-Control-Allow-Methods', '*')
    ..add('Access-Control-Expose-Headers', 'Date');
  if (request.method == 'OPTIONS') {
    return response.close();
  }

  final sent = await utf8.decodeStream(request);
  switch (request.uri.path) {
    case '/slow' || '/Items/c1/PlaybackInfo':
      await Future<void>.delayed(const Duration(milliseconds: 300));
    case '/Sessions/Playing/Stopped' || '/Videos/ActiveEncodings' || '/LiveStreams/Close':
      channel.sink.add('${request.uri}');
      await Future<void>.delayed(const Duration(milliseconds: 300));
    case '/gone':
      return (await response.detachSocket(writeHeaders: false)).destroy();
    case '/dropped' when _lost.add(channel):
      response.contentLength = 1;
      return (await response.detachSocket()).destroy();
    case '/moved':
      response
        ..statusCode = HttpStatus.found
        ..headers.set('Location', '/here');
    case '/page':
      response
        ..headers.set('Content-Type', 'text/html; charset=utf-8')
        ..write('any');
    case '/broken':
      response
        ..statusCode = int.parse(request.uri.queryParameters['status']!)
        ..headers.set('Content-Type', 'application/json; charset=utf-8')
        ..write('{"Name": "a');
    case '/long':
      response
        ..statusCode = int.parse(request.uri.queryParameters['status'] ?? '200')
        ..add(Uint8List(4000000));
    case '/dated':
      response.headers.date = DateTime.utc(2026, 12, 22, 20, 15);
    case '/echo':
      response
        ..statusCode = 201
        ..headers.set('Content-Type', 'application/json; charset=utf-8')
        ..add(
          utf8.encode(
            jsonEncode({
              'method': request.method,
              'type': '${request.headers.contentType}',
              'authorization': request.headers.value('Authorization'),
              'sent': sent,
              'size': 5368709120,
            }),
          ),
        );
  }
  await response.close();
}
