@Tags(['players'])
@TestOn('linux')
library;

import 'dart:io';

import 'package:client/platform/webos/player_library.dart';
import 'package:client/platform/webos/player_window.dart';
import 'package:client/platform/webos/webos_player.dart';
import 'package:flutter_test/flutter_test.dart';

import '../harness.dart';
import '../stand_ins/webos_stand_in.dart';
import 'player_promises.dart';
import 'video_server.dart';

/// The player for LG TVs, with mpv where the TV has its own.
void main() => describeWebosPlayer(FilmWay.library);

void describeWebosPlayer(FilmWay way) {
  giveWindows(TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger);

  describePlayer(
    () async {
      final folder = Directory.systemTemp.createTempSync('films');
      addTearDown(() => folder.deleteSync(recursive: true));
      final logger = MemoryLogger();
      final (app: _, tv: _, :findFilms) = await openFilms(folder, standIn: 'ndl_mpv.cc', logger: logger, way: way);
      return WebosPlayer(
        films: FilmLibrary(findFilms(), logger: logger),
        window: FilmWindow(logger: logger),
        appId: 'org.everyfin',
      );
    },
    serve: VideoServer.from(Directory(Platform.environment['TEST_VIDEOS']!)),
    // Only a TV knows these, and it counts what comes from elsewhere.
    knowsSdr: false,
    knowsHdr: false,
    countsOwn: false,
  );
}
