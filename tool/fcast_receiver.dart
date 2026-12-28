// Driven inside the disposable Linux receiver by test_fcast_receiver.sh.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cast/fcast.dart';
import 'package:cast/io.dart';
import 'package:core/core.dart';
import 'package:core/src/remote/fcast_link.dart';
import 'package:jellyfin_api/io.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

const film = 'film';
Map<String, Object> source(String id) => {'Id': id, 'Container': 'mp4', 'SupportsDirectPlay': true};
const limit = Duration(seconds: 16);
final movie = File('film.mp4');
final watched = Completer<void>();
final received = <String>{};

/// The only server is inside this container. Require a header specifically on the stream planned by core.
Future<void> serve(HttpRequest request) async {
  final path = request.uri.path;
  final response = request.response;
  final signed = request.headers.value('Authorization')?.contains('Token="synthetic"') ?? false;
  final body = await utf8.decoder.bind(request).join();
  if (path == '/Items/film/PlaybackInfo' || path == '/Items/intro/PlaybackInfo') {
    final id = request.uri.pathSegments[1];
    response.headers.contentType = ContentType.json;
    response.write(
      jsonEncode({
        'PlaySessionId': 'run-$id',
        'MediaSources': [source(id)],
      }),
    );
  } else if (path.startsWith('/Sessions/')) {
    response.statusCode = 204;
    if (path.endsWith('/Stopped')) {
      final report = jsonDecode(body) as Map<String, Object?>;
      print('Stopped ${report['ItemId']} at ${report['PositionTicks']} ticks');
      if (report['ItemId'] == film && !watched.isCompleted) watched.complete();
    }
  } else if (path.endsWith('.mp4')) {
    if (request.uri.queryParameters.keys.any((k) => k.toLowerCase() == 'apikey') ||
        !signed && path.startsWith('/Videos/')) {
      response.statusCode = 403;
    } else {
      if (received.add(path)) print('GET $path, header present $signed');
      final size = await movie.length();
      final range = request.headers.value('Range');
      final bytes = range == null ? null : RegExp(r'^bytes=(\d+)-(\d*)').firstMatch(range);
      final start = bytes == null ? 0 : int.parse(bytes[1]!);
      final last = min(size - 1, int.tryParse(bytes?[2] ?? '') ?? size - 1);
      if (bytes != null) {
        response.statusCode = 206;
        response.headers.set('Content-Range', 'bytes $start-$last/$size');
      }
      response.headers.set('Accept-Ranges', 'bytes');
      response.headers.contentType = ContentType('video', 'mp4');
      response.contentLength = last - start + 1;
      if (request.method != 'HEAD') await response.addStream(movie.openRead(start, last + 1));
    }
  } else {
    response.statusCode = 404;
  }
  await response.close();
}

/// Offer only v3 on loopback. This receiver announces its maximum (4) even to a v3 sender.
/// Give the line the negotiated version, without relaxing the app's requirement for TLS.
class _Legacy implements FCastChannel {
  _Legacy(this.socket, this.observing);
  final bool observing;
  final Socket socket;

  @override
  Stream<Uint8List> get incoming async* {
    final bytes = BytesBuilder();
    var greeted = false;
    await for (final chunk in socket) {
      if (greeted) {
        if (observing && latin1.decode(chunk).contains('synthetic')) {
          print('The second sender saw the test sign-in');
        }
        yield chunk;
        continue;
      }
      bytes.add(chunk);
      if (bytes.length < 4) continue;
      final length = ByteData.sublistView(bytes.toBytes()).getUint32(0, Endian.little);
      if (length < 2 || length > 1024) throw StateError('Invalid greeting');
      if (bytes.length < length + 4) continue;
      final packet = bytes.takeBytes();
      if (packet[4] != 11 || jsonDecode(utf8.decode(packet.sublist(5, length + 4)))['version'] != 4) {
        throw StateError('Expected a v4 receiver');
      }
      greeted = true;
      yield Uint8List.fromList([14, 0, 0, 0, 11, ...'{"version":3}'.codeUnits, ...packet.skip(length + 4)]);
    }
  }

  @override
  void add(Uint8List bytes) => socket.add(bytes);
  @override
  void cut() => socket.destroy();
  @override
  Future<void> secure(String fingerprint) => throw UnsupportedError('Legacy connection');
}

class _Log implements Logger {
  @override
  void debug(String message) {}
  @override
  void error(String message, [Object? error, StackTrace? stack]) => print('Report failed (${error.runtimeType})');
}

Future<void> main(List<String> args) async {
  final version = int.parse(args.first);
  final port = int.parse(args[1]);
  final fingerprint = version == 4 ? args[2] : null;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) => serve(request).onError<IOException>((_, _) {}));
  final base = Uri.parse('http://127.0.0.1:${server.port}');
  Future<FCastLine> open({bool observing = false}) async => version == 3
      ? FCastLine.open(
          _Legacy(await Socket.connect(server.address, port, timeout: limit), observing),
          advertisedVersion: 3,
        )
      : openFCastLine(server.address, port: port, fingerprint: fingerprint, advertisedVersion: version);
  var line = await open();
  print('Agreed version ${line.version}');
  if (line.version != version) throw StateError('Unexpected version');
  void show(FCastUpdate u) {
    final words = [
      if (u.failed) 'error',
      if (u.url != null) 'load',
      if (u.state != null) u.state!.name,
      if (u.position != null) 'at ${u.position!.inMilliseconds} ms',
      if (u.volume != null) 'volume ${u.volume}',
      if (u.speed != null) 'speed ${u.speed}',
    ];
    if (words.isNotEmpty) print('Receiver ${words.join(', ')}');
  }

  line.heard.listen(show);
  Future<FCastUpdate> hear(bool Function(FCastUpdate) test) => line.heard.firstWhere(test).timeout(limit);
  Future<void> expect(String what, void Function() send, bool Function(FCastUpdate) test) async {
    print('Asking for $what');
    final result = hear(test);
    send();
    await result;
  }

  void load(FCastLine sender, String name) => sender.play(url: '$base/$name.mp4', container: 'video/mp4', title: name);
  await expect('play without headers', () => load(line, 'plain'), (u) => u.state == FCastState.playing);
  await hear((u) => (u.position?.inMilliseconds ?? 0) > 600);
  await expect('pause', line.pause, (u) => u.state == FCastState.paused);
  await expect('resume', line.resume, (u) => u.state == FCastState.playing);
  await expect('seek', () => line.seek(const Duration(seconds: 5)), (u) => (u.position?.inSeconds ?? 0) >= 5);
  await expect('volume', () => line.setVolume(0.42), (u) => u.volume != null && (u.volume! - 0.42).abs() < 0.02);
  await Process.run('xdotool', [
    'search',
    '--name',
    'FCast Receiver',
    'windowfocus',
    'mousemove',
    '300',
    '150',
    'mousemove',
    '80',
    '42',
  ]);
  await expect('speed', () => line.setSpeed(1.5), (u) => u.speed == 1.5);
  await hear((u) => (u.position?.inMilliseconds ?? 0) > 6700);
  print('Stopping with the controls on the virtual screen');
  final idle = line.heard.map((u) => u.state).contains(FCastState.idle);
  await Process.run('xdotool', ['click', '1']);
  if (!await idle.timeout(limit)) {
    if (version != 3 || await line.ended != LineEnd.silent) throw StateError('Did not hear a stop');
    print('No legacy stop notice. Lost the player after 15 seconds.');
    line = await open();
    line.heard.listen(show);
  }

  final transport = IoTransport();
  late final FCastLink link;
  link = FCastLink(
    device: (
      id: 'fcast:test',
      name: 'Test',
      port: port,
      address: server.address.address,
      model: '',
      playing: '',
      hasPicture: true,
      fcast: (fingerprint: fingerprint, version: version),
    ),
    client: JellyfinClient(
      route: OneAddress(base),
      identity: const ClientIdentity(client: 'Test', version: '1', device: 'Test', deviceId: 'test'),
      transport: transport,
    ),
    logger: _Log(),
    streams: OpenStreams(),
    letIn: (_) async => (
      sender: CastSender(
        server: base,
        serverId: 'test',
        userId: 'viewer',
        device: 'Screen',
        deviceId: 'screen',
        bitrate: 10000000,
        token: 'synthetic',
      ),
      end: () async => print('Casting sign-in released'),
    ),
    onStep: (step) => print('Link ${step.name}'),
    onTrouble: (trouble) {
      print('Link ${trouble.name}');
      if (trouble == CastTrouble.gone) link.close();
    },
  )..connect(line);
  Future<void> start({bool withIntro = false}) => link.play(
    [
      for (final id in [if (withIntro) 'intro', film])
        BaseItemDto({
          'Id': id,
          'Name': id,
          'Type': 'Movie',
          'MediaType': 'Video',
          'RunTimeTicks': 120000000,
          'MediaSources': [source(id)],
        }),
    ],
    start: 0,
    from: Duration.zero,
    tracks: const TrackChoice(),
  );
  await start(withIntro: true);
  await hear((u) => (u.position?.inMilliseconds ?? 0) > 1400);
  if (!received.contains('/Videos/intro/stream.mp4')) throw StateError('No authorised intro');
  print('Asking for Next');
  final ended = hear((u) => u.state == FCastState.ended);
  await link.control(PlaystateCommand.nextTrack);
  await ended;
  await watched.future.timeout(limit);
  if (!received.contains('/Videos/film/stream.mp4')) throw StateError('No authorised stream');
  print('Stop reported to server');
  final second = await open(observing: true);
  final playing = hear((u) => u.state == FCastState.playing);
  await start();
  await playing;
  await expect('second sender', () => load(second, 'other'), (u) => u.url?.contains('other.mp4') ?? false);
  await line.ended.timeout(limit);
  await hearOnOther(second);
  final pid = int.parse(args.last);
  if (pid <= 1) throw StateError('Missing receiver pid');
  final killed = Process.killPid(pid, ProcessSignal.sigkill);
  if (!killed) throw StateError('Receiver already gone');
  print('After killing receiver: ${await second.ended.timeout(limit)}');
  await server.close(force: true);
  exit(0);
}

Future<void> hearOnOther(FCastLine second) async {
  await second.heard.firstWhere((u) => (u.position?.inMilliseconds ?? 0) > 200).timeout(limit);
}
