@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:jellyfin_api/io.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

void main() {
  test('hangs up on a line that opens after nobody waits for it any more', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final gaveUp = Completer<void>();
    final hungUp = Completer<void>();
    server.listen((request) async {
      await gaveUp.future;
      final socket = await WebSocketTransformer.upgrade(request);
      await socket.drain<void>();
      hungUp.complete();
    });
    const sut = IoSocketConnector(timeout: Duration(milliseconds: 50));

    await expectLater(
      sut.connect(Uri.parse('http://127.0.0.1:${server.port}/socket'), const {}),
      throwsA(isA<ServerUnreachable>()),
    );
    gaveUp.complete();

    await hungUp.future.timeout(const Duration(seconds: 5));
  });

  test('ends a line on which nothing comes back any more', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async => (await WebSocketTransformer.upgrade(request)).listen((_) {}));
    // A router on the way that has forgotten about the line once it is open.
    final router = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(router.close);
    router.listen((near) async {
      final far = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
      addTearDown(far.destroy);
      near.listen(far.add, onError: (_) {});
      var isFirst = true;
      far.listen((data) {
        if (isFirst) {
          near.add(data);
        }
        isFirst = false;
      }, onError: (_) {});
    });

    final socket = await const IoSocketConnector().connect(
      Uri.parse('http://127.0.0.1:${router.port}/socket'),
      const {},
      ping: const Duration(milliseconds: 50),
    );

    await expectLater(socket.messages.timeout(const Duration(seconds: 5)), emitsDone);
  });
}
