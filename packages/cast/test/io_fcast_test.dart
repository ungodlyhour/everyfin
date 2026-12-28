import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cast/fcast.dart';
import 'package:cast/io.dart';
import 'package:cast/src/digest.dart';
import 'package:cast/src/io_fcast.dart' show fcastFingerprint;
import 'package:test/test.dart';

void main() {
  test('the fingerprint covers the whole public key field and nothing about the issuer', () {
    final field = Uint8List.fromList([48, 3, 2, 1, 7]);
    for (final version in [
      [],
      [160, 3, 2, 1, 2],
    ]) {
      final fields = [
        ...version,
        for (var i = 0; i < 5; i++) ...[2, 1, i],
        ...field,
      ];
      final certificate = Uint8List.fromList([48, 6 + fields.length, 48, fields.length, ...fields, 48, 0, 3, 0]);
      expect(fcastFingerprint(certificate), base64.encode(Digest.sha256.of(field)));
    }
  });

  test('a TCP receiver on the advertised port hears the greeting, a pong and stop', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final first = server.first;
    final opening = openFCastLine(server.address, port: server.port);
    final peer = await first;
    addTearDown(peer.destroy);
    final got = Completer<void>();
    final bytes = <int>[];
    peer.listen((chunk) {
      bytes.addAll(chunk);
      if (bytes.length == 28) {
        got.complete();
      }
    });
    peer.add([14, 0, 0, 0, 11, ...utf8.encode('{"version":2}'), 1, 0, 0, 0, 12]);
    final line = await opening;
    line.stop();
    await got.future;
    expect(bytes, [14, 0, 0, 0, 11, ...utf8.encode('{"version":3}'), 1, 0, 0, 0, 13, 1, 0, 0, 0, 4]);
    await peer.close();
    expect(await line.ended, LineEnd.closed);
  });
}
