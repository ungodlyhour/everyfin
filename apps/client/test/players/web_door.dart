import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'video_server.dart';

/// Hands out the page that `web_app.dart` is, and does for it what no page can: it serves the videos and says how the tests go.
/// `tool/test_web_player.sh` starts it with the folder of the page, that of the videos and the script of hls.js. It says where
/// the page is, and ends once that is through.
Future<void> main(List<String> arguments) async {
  final [page, videos, hls] = arguments;
  final servers = <int, VideoServer>{};
  final door = await HttpServer.bind(InternetAddress.loopbackIPv4, int.parse(Platform.environment['PORT'] ?? '0'));
  print('http://${door.address.host}:${door.port}/');

  /// Nothing here takes so long.
  Timer wait() => Timer(const Duration(minutes: 2), () {
    print('The page says nothing any more.');
    exit(1);
  });
  var silence = wait();

  await for (final request in door) {
    final HttpRequest(:uri, :response) = request;
    if (request.method != 'POST') {
      final path = uri.path == '/' ? '/index.html' : uri.path;
      await _hand(File(path == '/hls.js' ? hls : '$page$path'), response, isPage: path == '/index.html');
      continue;
    }

    silence.cancel();
    silence = wait();
    final more = await utf8.decodeStream(request);
    switch (uri.pathSegments.skip(1).toList()) {
      case ['say']:
        print(more);
      case ['start']:
        final server = await VideoServer.start(Directory(videos));
        response.write(server.find(''));
        servers[server.find('').port] = server;
      case ['start-untrusted']:
        final server = await VideoServer.startUntrusted(Directory(videos));
        response.write(server.find(''));
        servers[server.find('').port] = server;
      case ['pieces', final port]:
        servers[int.parse(port)]!.pieces = int.parse(more);
      case ['empty', final port]:
        servers[int.parse(port)]!.isEmpty = bool.parse(more);
      case ['asked', final port]:
        response.write(await servers[int.parse(port)]!.countAsked(more.isEmpty ? null : more));
      case ['close', final port]:
        await servers.remove(int.parse(port))?.close();
    }
    await response.close();
    if (more.contains('All tests passed!') || more.contains('Some tests failed.')) {
      exit(more.contains('All tests passed!') ? 0 : 1);
    }
  }
}

final _types = {
  'html': ContentType.html,
  'js': ContentType('text', 'javascript', charset: 'utf-8'),
  'mjs': ContentType('text', 'javascript', charset: 'utf-8'),
  'wasm': ContentType('application', 'wasm'),
};

Future<void> _hand(File file, HttpResponse response, {required bool isPage}) async {
  if (isPage) {
    // Flutter's own page, but for the start of it. With ?js it takes the form for browsers without WebAssembly.
    final start = File('${file.parent.path}/flutter_bootstrap.js').readAsStringSync();
    response.headers.contentType = ContentType.html;
    response.write('<!DOCTYPE html><meta charset="utf-8"><body><script>self.everyfinFiles = {hls: "hls.js"};\n');
    response.write(
      start.replaceFirst(
        RegExp(r'_flutter\.loader\.load\([^]*\);'),
        '''
      const isScript = new URLSearchParams(location.search).has('js');
      _flutter.loader.load({config: {canvasKitBaseUrl: 'canvaskit/', renderer: isScript ? 'canvaskit' : 'skwasm'}});''',
      ),
    );
    response.write('</script></body>');
  } else if (file.existsSync()) {
    response.headers.contentType = _types[file.path.split('.').last] ?? ContentType.binary;
    await response.addStream(file.openRead());
  } else {
    response.statusCode = HttpStatus.notFound;
  }
  await response.close();
}
