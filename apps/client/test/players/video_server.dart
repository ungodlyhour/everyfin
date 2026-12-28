import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'video_source.dart';

/// A [VideoSource] in the program that runs the tests.
class VideoServer implements VideoSource {
  VideoServer._(this._server, this._files, {this.scheme = 'http'}) {
    // A handshake that a player breaks off is an error here as well.
    _server.listen((request) => _answer(request).onError<IOException>((_, _) {}), onError: (_) {});
  }

  static Future<VideoServer> start(Directory files) async =>
      VideoServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), files);

  /// One with a certificate that nobody vouches for.
  static Future<VideoServer> startUntrusted(Directory files) async {
    final context = SecurityContext()
      ..useCertificateChain('${files.path}/certificate.pem')
      ..usePrivateKey('${files.path}/key.pem');
    return VideoServer._(await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context), files, scheme: 'https');
  }

  static Serve from(Directory files) =>
      ({isTrusted = true}) => isTrusted ? start(files) : startUntrusted(files);

  static final _playlist = ContentType('application', 'vnd.apple.mpegurl');

  /// What a server calls these. A browser believes it, and looks no further.
  static final _types = {
    'mp4': ContentType('video', 'mp4'),
    'mkv': ContentType('video', 'x-matroska'),
    'ts': ContentType('video', 'mp2t'),
    'flac': ContentType('audio', 'flac'),
  };

  final HttpServer _server;
  final Directory _files;
  final String scheme;

  @override
  int pieces = 3;

  /// The names of everything it was asked for, in that order.
  final asked = <String>[];

  @override
  bool isEmpty = false;

  /// How many bytes a second the line carries, for all requests together. Null is as many as there are.
  int? pace;

  /// When everything that was sent so far is through a slow line.
  DateTime _free = DateTime(0);

  @override
  Future<int> countAsked([String? name]) async => asked.where((it) => name == null || it == name).length;

  @override
  Uri find(String name) => Uri(scheme: scheme, host: _server.address.host, port: _server.port, path: name);

  @override
  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final wanted = request.uri.pathSegments.last;
    asked.add(request.uri.pathSegments.join('/'));
    // A page in a browser comes from another address.
    request.response.headers.set(HttpHeaders.accessControlAllowOriginHeader, '*');
    final [name, ...kind] = wanted.split('.');
    final stopsHalfway = const {VideoSource.cut, VideoSource.interrupted, VideoSource.stalled}.contains(name);
    final file = File('${_files.path}/${stopsHalfway ? 'film.${kind.single}' : wanted}');
    if (name == VideoSource.silent) {
      return;
    }

    if (isEmpty || !file.existsSync()) {
      return _refuse(request);
    }

    if (kind.lastOrNull == 'm3u8') {
      return _sendList(request, file);
    }

    final range = _readRange(request);
    final from = range == null ? 0 : int.parse(range[1]!);
    final (length, half) = (file.lengthSync(), file.lengthSync() ~/ 2);
    final end = min(length, (int.tryParse(range?[2] ?? '') ?? length) + 1);
    // What is in an MKV is said at its end, and a player may look there first.
    if (name == VideoSource.cut && (kind.single == 'mkv' ? from == half : from >= half)) {
      return _refuse(request);
    }

    final response = request.response
      ..statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent
      ..contentLength = end - from
      ..headers.contentType = _types[kind.lastOrNull]
      ..headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    if (range != null) {
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $from-${end - 1}/$length');
    }
    if (stopsHalfway && from < half && end > half) {
      return _sendPart(response, file.readAsBytesSync().sublist(from, half), isLast: name == VideoSource.stalled);
    }

    await response.addStream(file.openRead(from, end).asyncMap(_wait));
    return response.close();
  }

  Future<List<int>> _wait(List<int> part) async {
    if (pace case final pace?) {
      final now = DateTime.now();
      final time = Duration(microseconds: part.length * Duration.microsecondsPerSecond ~/ pace);
      _free = (_free.isAfter(now) ? _free : now).add(time);
      await Future<void>.delayed(_free.difference(now));
    }
    return part;
  }

  Future<void> _refuse(HttpRequest request) {
    request.response.statusCode = HttpStatus.notFound;
    return request.response.close();
  }

  static RegExpMatch? _readRange(HttpRequest request) =>
      RegExp(r'bytes=(\d+)-(\d*)').firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');

  /// As servers do, with every piece so far and without an end until all of them are there. Only of the file behind a list they
  /// hand out a part.
  Future<void> _sendList(HttpRequest request, File file) async {
    final lines = await file.readAsLines();
    final last = lines.lastIndexOf('live${pieces - 1}.ts');
    final isGrown = request.uri.pathSegments.length > 1;
    final text = [
      for (final line in lines.take(last < 0 ? lines.length : last + 1))
        isGrown && line.startsWith('live') ? 'hls/live/$line' : line,
    ].join('\n');
    final response = request.response..headers.contentType = _playlist;
    if (_readRange(request) case final range? when request.uri.path.endsWith(VideoSource.grownFile)) {
      final from = int.parse(range[1]!);
      response
        ..statusCode = HttpStatus.partialContent
        ..headers.set(HttpHeaders.contentRangeHeader, 'bytes $from-${text.length - 1}/${text.length}')
        ..write(text.substring(from));
    } else {
      response.write(text);
    }
    await response.close();
  }

  /// Less than was announced. When it [isLast] it comes bit by bit, and the player waits for more.
  Future<void> _sendPart(HttpResponse response, Uint8List part, {required bool isLast}) async {
    final socket = await response.detachSocket();
    // The player may leave at any time.
    socket.done.ignore();
    if (!isLast) {
      socket.add(part);
      return socket.close();
    }

    const bits = 20;
    for (var bit = 0; bit < bits; bit++) {
      socket.add(part.sublist(part.length * bit ~/ bits, part.length * (bit + 1) ~/ bits));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
