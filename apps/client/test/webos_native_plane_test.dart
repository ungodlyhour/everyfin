@TestOn('linux')
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:client/platform/shared/c_library.dart';
import 'package:client/platform/webos/film_plane.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'stand_ins/webos_stand_in.dart';

/// The way to the plane of a TV with webOS 4 as it is in the app, with a library behind it that stands in for the TV's. How a real one
/// behaves has to be seen on a TV.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory folder;
  // Whatever name it has, a program takes the first one for all.
  Future<DynamicLibrary>? tv;
  Future<List<String>> readSaid() async {
    final say = (await tv!).lookupFunction<Pointer<Uint8> Function(), Pointer<Uint8> Function()>('stand_in_said');
    return const LineSplitter().convert(readText(say()));
  }

  setUp(() => folder = Directory.systemTemp.createTempSync('plane'));
  tearDown(() => folder.deleteSync(recursive: true));

  // This comes first: once the library of the other one is there, this program has it for good.
  test('A TV without that library has no plane', () async {
    final sut = FilmPlane(NativePlane(await openPlane(folder)), appId: 'org.everyfin', logger: MemoryLogger());

    expect(sut.open(), isFalse);
  });

  test('A TV that keeps its plane has no one left to talk to', () async {
    await (tv ??= openPlaneOfTv(folder));
    final sut = FilmPlane(NativePlane(await openPlane(folder)), appId: 'refused', logger: MemoryLogger());

    expect((sut.open(), sut.isRefused), (false, true));
    // What the library says after its no would end this program if somebody still listened in vain.
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(await readSaid(), ['opened by refused, kind 0', 'given back']);
  });

  test(
    'A film has a picture once the plane has heard all of it, and the app gives the plane back as it ends',
    () async {
      await (tv ??= openPlaneOfTv(folder));
      final before = (await readSaid()).length;
      final app = await openPlane(folder);
      final end = app.lookupFunction<Void Function(), void Function()>('_Z8EndPlanev');
      final logger = MemoryLogger();
      final sut = FilmPlane(NativePlane(app), appId: 'org.everyfin', logger: logger);

      expect(sut.open(), isTrue);
      sut
        ..hear('film-1', {
          'videoInfo': {'width': 1280, 'height': 720},
        })
        ..hear('film-1', {'loadCompleted': <String, Object?>{}})
        ..hear('film-1', {'playing': <String, Object?>{}});
      for (var time = 0; time < 100 && !(await readSaid()).contains('there is a picture'); time++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final said = [...(await readSaid()).skip(before)];
      expect(said, isNot(contains('too early')));
      expect(said.first, 'opened by org.everyfin, kind 0');
      expect(
        said,
        containsAllInOrder([
          'film film-1',
          'state 1 1',
          startsWith('picture {'),
          'place 0,0 1920x1080, the whole screen',
        ]),
      );
      expect(said.last, 'there is a picture');
      expect(logger.lines.join('\n'), contains('done'));

      end();

      expect((await readSaid()).skip(before + said.length), ['state 1 0', 'the plane is black', 'given back']);
      expect(
        NativePlane(app).open('org.everyfin', (_, _, _) {}),
        isNull,
        reason: 'nobody gets it at the end of the app',
      );
    },
  );

  test('An app that asks for the plane as it ends hears nothing once it has ended', () async {
    await (tv ??= openPlaneOfTv(folder));
    final app = await openPlane(folder);
    final library = '${folder.path}/libplane.so';
    final words = <String>[];
    final hear = NativeCallable<Void Function(Int64, Int64, Pointer<Uint8>)>.listener((
      int _,
      int _,
      Pointer<Uint8> word,
    ) {
      words.add(readText(word));
      release(word.cast());
    });
    addTearDown(hear.close);
    final listener = hear.nativeFunction.address;
    final answers = <Future<int>>[];
    Future<void> ask(String appId) async {
      final begun = ReceivePort();
      answers.add(_openElsewhere(library, appId, listener, begun.sendPort));
      await begun.first;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }

    // The first keeps the plane busy, so that the second waits for it, and the end of the app behind that one.
    await ask('refused slowly');
    await ask('org.everyfin');
    app.lookupFunction<Void Function(), void Function()>('_Z8EndPlanev')();
    await answers.wait;
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(await readSaid(), containsAllInOrder(['opened by refused slowly, kind 0', 'given back']));
    expect(words, isNot(contains('org.everyfin')));
  });
}

/// On a thread of its own, as somebody may whose app is ending.
Future<int> _openElsewhere(String library, String appId, int listener, SendPort begun) =>
    Isolate.run(() => _open(library, appId, listener, begun));

int _open(String library, String appId, int listener, SendPort begun) {
  final open = DynamicLibrary.open(library)
      .lookupFunction<Int64 Function(Pointer<Uint8>, Pointer<Void>), int Function(Pointer<Uint8>, Pointer<Void>)>(
        'everyfin_plane_open',
      );
  begun.send(null);
  return withText(appId, (appId) => open(appId, Pointer.fromAddress(listener)));
}
