@TestOn('linux')
library;

import 'dart:io';

import 'package:client/platform/webos/player_library.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'stand_ins/webos_stand_in.dart';

/// In a file of its own, because a program has one library of that name.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('A TV from before webOS 26 says that it is too old for films, and not that they are broken', () async {
    final folder = Directory.systemTemp.createTempSync('films');
    addTearDown(() => folder.deleteSync(recursive: true));
    final (tv: _, :app) = await openFilms(folder, standIn: 'ndl_media.cc', isOld: true);
    final sut = FilmLibrary(NativeFilms(app), logger: MemoryLogger());

    await expectLater(
      sut.take('window', (_) {}),
      throwsA(isA<SystemTooOld>().having((error) => error.reason, 'reason', contains('InitWithWindowId'))),
    );
  });
}
