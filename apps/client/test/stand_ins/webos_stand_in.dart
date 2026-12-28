import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:client/platform/shared/c_library.dart';
import 'package:client/platform/webos/player_library.dart';
import 'package:client/platform/webos/service_films.dart';
import 'package:client/platform/webos/tv_services.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which films an LG TV has for an app.
enum FilmWay {
  /// Those of its library, as from webOS 26 on.
  library,

  /// Those of its media service, because its library is that of webOS 5.
  service,
}

/// The way to the films of an LG TV as it is in the app, compiled for this computer into the [folder], with one of the stand-ins
/// beside this behind it. The [tv] is where they are.
Future<({DynamicLibrary tv, DynamicLibrary app, Films Function() findFilms})> openFilms(
  Directory folder, {
  required String standIn,
  required Logger logger,
  FilmWay way = FilmWay.library,
}) async {
  final isOld = way == FilmWay.service;
  Future<void> compile(List<String> sources, String library) async {
    final result = await Process.run('c++', [
      ...['-std=c++17', '-O1', '-fPIC', '-shared', '-pthread', '-Iwebos/ndl', ...sources],
      // Both have the functions of the library in them, and each takes its own.
      ...['-Wl,-Bsymbolic', '-Wl,-soname,$library', '-o', '${folder.path}/$library', '-ldl'],
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  }

  final source = 'test/stand_ins/$standIn';
  await [
    compile([if (isOld) '-DOLD_TV', source], 'libNDL_media.so.1'),
    if (isOld) compile([source, 'test/stand_ins/media_service.cc'], 'libmedia_service.so'),
    compile(['webos/runner/films.cc'], 'libfilms.so'),
  ].wait;
  DynamicLibrary open(String library) => DynamicLibrary.open('${folder.path}/$library');
  // The other one finds it by its name, because it is there already.
  final library = open('libNDL_media.so.1');
  final app = open('libfilms.so');
  final tv = isOld ? open('libmedia_service.so') : library;
  if (isOld) {
    _MediaService(tv);
  }
  return (
    tv: tv,
    app: app,
    findFilms: () => FilmsOfTv(
      library: NativeFilms(app),
      service: ServiceFilms(TvServices(logger), appId: 'org.everyfin'),
      logger: logger,
    ),
  );
}

/// The bus of the TV with nothing on it but the service for films, as the program around the app passes that on (`channels.cc`).
class _MediaService {
  _MediaService(DynamicLibrary library)
    : _ask = library
          .lookupFunction<
            Void Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, UnsignedLong, Pointer<Void>),
            void Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, int, Pointer<Void>)
          >('media_service_ask'),
      _leave = library.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>(
        'media_service_leave',
      ) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel('everyfin/bus', JSONMethodCodec()), _onCall)
      ..setMockStreamHandler(
        const EventChannel('everyfin/bus/answers', JSONMethodCodec()),
        MockStreamHandler.inline(onListen: (_, sink) => _sink = sink),
      );
  }

  final void Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, int, Pointer<Void>) _ask;
  final void Function(Pointer<Uint8>) _leave;
  late final _hearing = NativeCallable<Void Function(UnsignedLong, Pointer<Uint8>)>.listener(_onSaid)
    ..keepIsolateAlive = false;

  MockStreamHandlerEventSink? _sink;
  int _count = 0;
  final _waiting = <int, Completer<Object?>>{};

  /// Who follows something, by the number that the app has given it.
  final _followed = <int, ({int number, String name})>{};

  Future<Object?> _onCall(MethodCall call) async {
    final asked = (call.arguments as Map<Object?, Object?>).cast<String, Object?>();
    if (call.method == 'forget') {
      final question = _followed.keys.firstWhere((question) => _followed[question]!.number == asked['number']);
      withText(_followed.remove(question)!.name, _leave);
      return null;
    }

    final name = asked['name'] as String? ?? '';
    final question = ++_count;
    final answer = call.method == 'ask' ? _waiting[question] = Completer() : null;
    if (answer == null) {
      _followed[question] = (number: asked['number']! as int, name: name);
    }
    withText(
      name,
      (name) => withText(
        (asked['address']! as String).split('/').last,
        (method) => withText(
          jsonEncode(asked['question']),
          (text) => _ask(name, method, text, question, _hearing.nativeFunction.cast()),
        ),
      ),
    );
    return answer?.future;
  }

  void _onSaid(int question, Pointer<Uint8> text) {
    final said = jsonDecode(readText(text));
    release(text.cast());
    _waiting.remove(question)?.complete(said);
    if (_followed[question] case (:final number, name: _)) {
      _sink?.success({'number': number, 'answer': said});
    }
  }
}

/// The way to the plane of a TV with webOS 4, compiled in the same way.
Future<DynamicLibrary> openPlane(Directory folder) =>
    _compile('c++', 'webos/runner/plane.cc', '${folder.path}/libplane.so');

/// And what stands in for the library of that TV. From then on [openPlane] finds it.
Future<DynamicLibrary> openPlaneOfTv(Directory folder) =>
    _compile('cc', 'test/stand_ins/acb.c', '${folder.path}/libAcbAPI.so.1');

Future<DynamicLibrary> _compile(String compiler, String source, String library) async {
  final result = await Process.run(compiler, [
    ...['-O1', '-fPIC', '-shared', '-pthread', source],
    ...['-Wl,-soname,${library.split('/').last}', '-o', library, '-ldl'],
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return DynamicLibrary.open(library);
}

/// A TV that has a window for every film.
void giveWindows(TestDefaultBinaryMessenger messenger) => messenger.setMockMethodCallHandler(
  const MethodChannel('everyfin/film_windows'),
  (call) async => call.method == 'open' ? 'window' : null,
);
