import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/core.dart';

/// A small web server for each box, which knows one address and takes nothing else there than a letter.
class LanLetterBoxes implements LetterBoxes {
  const LanLetterBoxes({Future<List<InternetAddress>> Function() findOwn = _findOwn}) : _find = findOwn;

  final Future<List<InternetAddress>> Function() _find;

  static const _mostBytes = 16 * 1024;

  static Future<List<InternetAddress>> _findOwn() async => [
    for (final network in await NetworkInterface.list(type: InternetAddressType.IPv4)) ...network.addresses,
  ];

  @override
  Future<LetterBox> open(String name, {required LetterReader onLetter}) async {
    try {
      final own = await _find();
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      server.listen((request) => unawaited(_answer(request, name, onLetter).onError<Exception>((_, _) {})));
      return _LanLetterBox(server, [
        // A VPN or the internet is no way for a phone in the same room.
        for (final home in homeNetworks)
          for (final InternetAddress(:address) in own)
            if (home.hasMatch(address)) Uri.parse('http://$address:${server.port}/$name'),
      ]);
    } on IOException catch (error) {
      throw LetterBoxFailed('$error');
    }
  }

  static Future<void> _answer(HttpRequest request, String name, LetterReader onLetter) async {
    final isLetter =
        request.method == 'POST' &&
        request.uri.path == '/$name' &&
        request.contentLength > 0 &&
        request.contentLength <= _mostBytes;
    final letter = BytesBuilder(copy: false);
    if (isLetter) {
      await request.forEach(letter.add);
    }
    final answer = isLetter ? onLetter(letter.takeBytes()) : null;
    final hasWords = answer != null && answer.isNotEmpty;
    request.response
      ..statusCode = switch (answer) {
        null => HttpStatus.notFound,
        _ when hasWords => HttpStatus.ok,
        _ => HttpStatus.noContent,
      }
      ..contentLength = hasWords ? answer.length : 0;
    if (hasWords) {
      request.response.add(answer);
    }
    await request.response.close();
  }

  @override
  Future<Uint8List?> deliver(Uri address, Uint8List letter) async {
    final client = HttpClient()..connectionTimeout = letterLimit;
    try {
      final request = await client.postUrl(address);
      request
        ..contentLength = letter.length
        ..add(letter);
      final response = await request.close();
      final answer = BytesBuilder(copy: false);
      await for (final part in response) {
        answer.add(part);
        if (answer.length > _mostBytes) {
          return null;
        }
      }
      return switch (response.statusCode) {
        HttpStatus.ok || HttpStatus.noContent => answer.takeBytes(),
        _ => null,
      };
    } on IOException {
      return null;
    } finally {
      client.close();
    }
  }
}

class _LanLetterBox implements LetterBox {
  _LanLetterBox(this._server, this.addresses);

  final HttpServer _server;

  @override
  final List<Uri> addresses;

  /// What it is answering still goes out.
  @override
  void close() => unawaited(_server.close());
}
