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
  Future<LetterBox> open(String name, {required bool Function(Uint8List letter) onLetter}) async {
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

  static Future<void> _answer(HttpRequest request, String name, bool Function(Uint8List letter) onLetter) async {
    final isLetter =
        request.method == 'POST' &&
        request.uri.path == '/$name' &&
        request.contentLength > 0 &&
        request.contentLength <= _mostBytes;
    final letter = BytesBuilder(copy: false);
    if (isLetter) {
      await request.forEach(letter.add);
    }
    request.response.statusCode = isLetter && onLetter(letter.takeBytes()) ? HttpStatus.noContent : HttpStatus.notFound;
    await request.response.close();
  }

  @override
  Future<bool> deliver(Uri address, Uint8List letter) async {
    final client = HttpClient()..connectionTimeout = letterLimit;
    try {
      final request = await client.postUrl(address);
      request
        ..contentLength = letter.length
        ..add(letter);
      final answer = await request.close();
      return answer.statusCode == HttpStatus.noContent;
    } on IOException {
      return false;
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
