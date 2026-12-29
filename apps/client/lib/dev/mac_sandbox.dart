import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../app.dart';
import '../client.dart';
import '../constants.dart';
import '../i18n.dart';
import '../platform/macos/mac_platform.dart';
import '../platform/shared/computer.dart';
import '../platform/shared/file_store.dart';
import '../scope.dart';
import '../screens/connect_screen.dart';

/// Only tool/test_mac_sandbox.sh opens this build. Nothing outside the Mac answers it.
void main() => runClient((logger, {required http}) async {
  final mac = await MacPlatform.load(logger, http: http);
  unawaited(_try(mac));
  return mac;
}, on: DeviceKind.computer);

Future<void> _try(MacPlatform mac) async {
  try {
    await _check(mac).timeout(const Duration(seconds: 45));
    stdout.writeln('The first page, the container and a second of video are there');
    await stdout.flush();
    await mac.exit();
  } on Object catch (error, stack) {
    stderr.writeln('$error\n$stack');
    exit(1);
  }
}

Future<void> _check(MacPlatform mac) async {
  if (!isForShops) {
    throw StateError('This build is missing FOR_SHOPS');
  }
  var connected = false;
  void look(Element element) {
    if (element.widget is ConnectScreen && element.size?.isEmpty == false) {
      connected = true;
    }
    element.visitChildren(look);
  }

  while (!connected) {
    await WidgetsBinding.instance.endOfFrame;
    rootBoundary.currentContext?.visitChildElements(look);
  }
  if (ServicesScope.of(rootBoundary.currentContext!).versions != null) {
    throw StateError('The shop copy offers new versions');
  }
  final folders = (await Computer.channel.invokeMapMethod<String, String>('folders'))!;
  for (final path in folders.values) {
    if (!path.contains('/Library/Containers/org.everyfin.sandbox/Data/Library/')) {
      throw StateError('A folder is outside the container');
    }
  }
  await mac.store.write('check', 'kept');
  final saved = await FileStore.open(Directory(folders['data']!));
  if (saved.read('check') != 'kept') {
    throw StateError('The settings cannot be read back');
  }

  await mac.spare.write('check', Uint8List.fromList([1]));
  if ((await mac.spare.read('check'))?.single != 1) {
    throw StateError('The cache cannot be read back');
  }

  final contents = File(Platform.resolvedExecutable).parent.parent;
  final film = await File('${contents.path}/Resources/check.mp4').readAsBytes();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    final response = request.response;
    final range = request.headers.value(HttpHeaders.rangeHeader);
    final start = int.parse(RegExp(r'^bytes=(\d+)-').firstMatch(range ?? '')?[1] ?? '0');
    if (range != null) {
      response.statusCode = HttpStatus.partialContent;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-${film.length - 1}/${film.length}');
    }
    response.contentLength = film.length - start;
    response.add(film.sublist(start));
    unawaited(response.close());
  });
  final session = await mac.player.open(Uri.parse('http://127.0.0.1:${server.port}/check.mp4'));
  await session.prepare();
  final start = await session.getPosition();
  await session.play();
  while (await session.getPosition() - start < const Duration(seconds: 1)) {
    await WidgetsBinding.instance.endOfFrame;
  }
  if (await session.getShownRange() == null) {
    throw StateError('mpv decoded no picture');
  }
  await session.close();
  await server.close(force: true);
}
