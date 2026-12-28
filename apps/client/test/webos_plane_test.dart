import 'dart:convert';

import 'package:client/platform/webos/film_plane.dart';
import 'package:client/platform/webos/player_library.dart';
import 'package:client/platform/webos/player_window.dart';
import 'package:client/platform/webos/service_films.dart';
import 'package:client/platform/webos/tv_services.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'tv_bus.dart';

/// What the media service of a TV with webOS 4 says of a film in 720p.
const _picture = {
  'videoInfo': {
    'mediaId': 'film-1',
    'width': 1280,
    'height': 720,
    'frameRate': 24.0,
    'bitRate': 4139352,
    'pixelAspectRatio': '1:1',
    'mode3D': '2d',
    'actual3D': '2d',
    'scanType': 'progressive',
    'hdrType': 'none',
  },
};

Map<String, Object?> _said(String what, [String film = 'film-1']) => {
  what: {'mediaId': film},
};

Map<String, Object?> _pictureOf(int width) => {
  'videoInfo': {..._picture['videoInfo']!, 'width': width},
};

class _Plane implements NativePlane {
  bool? answer = true;

  /// Whether the TV says that it is done, as soon as it is asked.
  bool isQuick = true;
  bool isWilling = true;
  int opened = 0;
  final asked = <String>[];
  late PlaneTold tell;
  int _tasks = 0;

  int _begin(String what) {
    asked.add(what);
    if (!isWilling) {
      return -1;
    }

    final task = ++_tasks;
    if (isQuick) {
      Future.microtask(() => tell(task, 1, ''));
    }
    return task;
  }

  @override
  bool? open(String appId, PlaneTold onTold) {
    opened++;
    tell = onTold;
    return answer;
  }

  @override
  int take(String film) {
    asked.add('take $film');
    return 0;
  }

  @override
  int setState(PlaneState state, {required bool isSeen}) => _begin('${isSeen ? 'front' : 'behind'} ${state.name}');

  @override
  int describe(String picture) => _begin('describe ${((jsonDecode(picture) as Map)['video'] as Map)['width']}');

  @override
  int fill() => _begin('fill');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Plane plane;
  late FilmPlane sut;

  setUp(() {
    plane = _Plane();
    sut = FilmPlane(plane, appId: 'org.everyfin', logger: MemoryLogger());
  });

  List<String> readAsked() {
    final asked = [...plane.asked];
    plane.asked.clear();
    return asked;
  }

  const pause = Duration(milliseconds: 200);

  /// Longer than all of it takes.
  Future<void> show(WidgetTester tester, [String film = 'film-1']) async {
    sut
      ..open()
      ..hear(film, _picture)
      ..hear(film, _said('loadCompleted', film))
      ..hear(film, _said('playing', film));
    await tester.pump(pause);
    await tester.pump(pause);
    await tester.pump(const Duration(milliseconds: 300));
  }

  test('A TV without a plane, or one that keeps it, is asked once and told nothing', () {
    for (final answer in [null, false]) {
      final plane = _Plane()..answer = answer;
      final sut = FilmPlane(plane, appId: 'org.everyfin', logger: MemoryLogger());

      expect((sut.open(), sut.open(), sut.isRefused), (false, false, answer == false));

      sut.hear('film-1', _said('loadCompleted'));
      expect(plane.opened, 1);
      expect(plane.asked, isEmpty);
    }
  });

  testWidgets('A film gets the plane bit by bit, with a pause for the TV after each', (tester) async {
    sut
      ..open()
      ..hear('film-1', _picture)
      ..hear('film-1', _said('loadCompleted'))
      ..hear('film-1', _said('playing'));
    expect(readAsked(), ['take film-1']);

    await tester.pump(pause);
    expect(readAsked(), ['front there']);

    await tester.pump(pause);
    expect(readAsked(), ['describe 1280']);

    await tester.pump(pause);
    expect(readAsked(), isEmpty);

    await tester.pump(const Duration(milliseconds: 100));
    expect(readAsked(), ['fill', 'front playing']);
  });

  testWidgets('A TV that takes longer is waited for, but not for ever', (tester) async {
    plane.isQuick = false;
    sut
      ..open()
      ..hear('film-1', _picture)
      ..hear('film-1', _said('loadCompleted'));
    await tester.pump(pause);
    readAsked();

    await tester.pump(const Duration(milliseconds: 900));
    expect(readAsked(), isEmpty);
    plane.tell(1, 1, '');
    await tester.pump();
    expect(readAsked(), ['describe 1280']);

    await tester.pump(const Duration(seconds: 1));
    expect(readAsked(), ['fill']);
  });

  testWidgets('What the picture is made of may come last', (tester) async {
    sut
      ..open()
      ..hear('film-1', _said('loadCompleted'))
      ..hear('film-1', _said('playing'));
    await tester.pump(pause);
    await tester.pump(const Duration(seconds: 5));
    expect(readAsked(), ['take film-1', 'front there']);

    sut.hear('film-1', _picture);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(readAsked(), ['describe 1280', 'fill', 'front playing']);
  });

  testWidgets('It hears of each pause, and of another picture, but not of the same one again', (tester) async {
    await show(tester);
    readAsked();

    sut
      ..hear('film-1', _said('paused'))
      ..hear('film-1', _said('playing'))
      ..hear('film-1', _picture)
      ..hear('film-1', _pictureOf(1920));
    await tester.pump(const Duration(seconds: 1));

    expect(readAsked(), ['front paused', 'fill', 'front playing', 'describe 1920']);
  });

  testWidgets('A film gives the plane back before it goes, and only the one that has it', (tester) async {
    await show(tester);
    await show(tester, 'film-2');
    readAsked();

    sut.leave('film-1');
    expect(readAsked(), isEmpty);
    sut
      ..leave('film-2')
      ..hear('film-2', _said('unloadCompleted', 'film-2'));

    expect(readAsked(), ['front gone']);
  });

  testWidgets('A picture that changes while the TV is busy with it comes next, and before the screen', (tester) async {
    sut
      ..open()
      ..hear('film-1', _picture)
      ..hear('film-1', _said('loadCompleted'));
    await tester.pump(pause);
    await tester.pump(pause);
    sut.hear('film-1', _pictureOf(1920));
    readAsked();

    await tester.pump(const Duration(milliseconds: 300));
    expect(readAsked(), ['describe 1920']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(readAsked(), ['fill']);

    sut
      ..hear('film-1', _pictureOf(3840))
      ..hear('film-1', _pictureOf(1280));
    expect(readAsked(), ['describe 3840']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(readAsked(), ['describe 1280']);
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('Once another film has the plane, the TV hears nothing of the one before', (tester) async {
    await show(tester);
    await show(tester, 'film-2');
    readAsked();

    sut
      ..hear('film-1', _pictureOf(1920))
      ..hear('film-1', _said('paused'));

    expect(readAsked(), isEmpty);
  });

  testWidgets('A TV that says no to a film is asked no more, and whoever plays it hears of that', (tester) async {
    final refused = <String>[];
    plane.isWilling = false;
    sut
      ..onRefused = refused.add
      ..open()
      ..hear('film-1', _picture)
      ..hear('film-1', _said('loadCompleted'));

    await tester.pump(pause);
    await tester.pump(const Duration(seconds: 1));

    expect(readAsked(), ['take film-1', 'front there']);
    expect(refused, ['film-1']);
    expect((sut.isRefused, sut.open()), (true, false));
  });

  testWidgets('It keeps the plane through an error, as after a jump that the TV did not make', (tester) async {
    await show(tester);
    readAsked();

    sut.hear('film-1', {
      'error': {'errorCode': 700},
    });

    expect(readAsked(), isEmpty);
  });

  testWidgets('A film that goes in the middle of that is told no more of', (tester) async {
    sut
      ..open()
      ..hear('film-1', _picture)
      ..hear('film-1', _said('loadCompleted'));
    await tester.pump(pause);
    sut.leave('film-1');
    readAsked();

    await tester.pump(const Duration(seconds: 2));

    expect(readAsked(), isEmpty);
  });

  testWidgets('Behind another app and back, the TV hears each time that the film is there', (tester) async {
    await show(tester);
    readAsked();

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    sut.hear('film-1', _said('paused'));
    expect(readAsked(), ['behind there']);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(readAsked(), ['front there', 'fill', 'front paused']);
  });

  group('On a TV without windows for films', () {
    const service = 'com.webos.media';
    const windows = MethodChannel('everyfin/film_windows');
    late TvBus bus;
    late List<String> asked;

    setUp(() {
      asked = [];
      bus = TvBus();
      for (final method in const ['load', 'subscribe', 'notifyForeground', 'setSubtitleEnable', 'unload']) {
        bus.answers['$service/$method'] = {'returnValue': true, 'mediaId': 'film-1'};
      }
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        ..setMockMethodCallHandler(windows, (call) async {
          asked.add(call.method);
          throw PlatformException(code: 'no_window');
        });
      addTearDown(() => messenger.setMockMethodCallHandler(windows, null));
    });

    test('the plane is its window, and nobody asks for another one', () async {
      final window = FilmWindow(logger: MemoryLogger(), plane: sut);

      expect(await window.open(isFree: true), FilmPlane.window);
      window.onHidden();
      expect(await window.open(isFree: true), FilmPlane.window);
      await window.show(Rect.zero, place: Rect.zero);

      expect(asked, ['open']);
      expect(plane.opened, 1);
    });

    test('and without a plane there is none, and the next film asks again', () async {
      plane.answer = null;
      final window = FilmWindow(logger: MemoryLogger(), plane: sut);

      expect(await window.open(isFree: true), '');
      expect(await window.open(isFree: true), '');

      expect(asked, ['open', 'open']);
    });

    test('the plane hears what the media service says of a film, and gives it back before the film goes', () async {
      final films = FilmLibrary(
        ServiceFilms(TvServices(MemoryLogger()), appId: 'org.everyfin', plane: sut),
        logger: MemoryLogger(),
      );
      sut.open();
      final place = await films.take(FilmPlane.window, (_) {});

      await films.ask(
        FilmCall.load,
        place: place,
        text: 'http://a/main.m3u8',
        options: '{"mediaTransportType":"HLS","option":{"windowId":"plane"}}',
      );
      await pumpEventQueue();
      await bus.say('$service/subscribe', _said('loadCompleted'));
      final leaving = films.release(place);
      // The service may still be busy with what came before.
      await bus.say('$service/subscribe', _said('loadCompleted'));
      await bus.say('$service/subscribe', _said('unloadCompleted'));
      await leaving;

      expect(bus.questionsFor('$service/load').single['payload'], {
        'option': {'windowId': 'plane'},
      });
      expect(readAsked(), ['take film-1', 'front gone']);
    });

    test('where the TV keeps the plane after all, the film fails and the next one has no window', () async {
      final films = FilmLibrary(
        ServiceFilms(TvServices(MemoryLogger()), appId: 'org.everyfin', plane: sut),
        logger: MemoryLogger(),
      );
      final window = FilmWindow(logger: MemoryLogger(), plane: sut);
      final said = <String>[];
      plane.isWilling = false;
      final place = await films.take(await window.open(isFree: true), said.add);
      await films.ask(FilmCall.load, place: place, text: 'http://a/film.mkv', options: '{}');
      await pumpEventQueue();

      await bus.say('$service/subscribe', _said('loadCompleted'));
      await Future<void>.delayed(pause);

      expect(said.last, contains('no plane'));
      expect((await window.open(isFree: true), window.isRefused), ('', true));
    });
  });

  test('The plane is told of the picture in the words of LG', () {
    expect(describePicture('film-1', _picture['videoInfo']!), {
      'context': 'film-1',
      'content': 'movie',
      'video': {
        'scanType': 'VIDEO_PROGRESSIVE',
        'width': 1280,
        'height': 720,
        'bitRate': 4139352,
        'frameRate': 24.0,
        'adaptive': false,
        'path': 'network',
        'pixelAspectRatio': {'width': 1, 'height': 1},
        'data3D': {'currentPattern': '2d', 'typeLR': 'LR', 'originalPattern': '2d'},
        'hdrType': 'none',
      },
    });
  });

  test('Light and colours go along as they are, and so does the way pictures lie side by side', () {
    const light = {'maxContentLightLevel': 1000};
    const colours = {
      'transferCharacteristics': 16,
      'colorPrimaries': 9,
      'matrixCoeffs': 9,
      'videoFullRangeFlag': false,
    };

    final video =
        describePicture('film-1', {
              'width': 3840,
              'height': 2160,
              'pixelAspectRatio': '4:3',
              'mode3D': 'side_side_RL',
              'actual3D': 'bottom_top',
              'hdrType': 'HDR10',
              'SEI': light,
              'VUI': colours,
            })['video']!
            as Map<String, Object?>;

    expect(video['mediaSei'], light);
    expect(video['mediaVui'], colours);
    expect(video['hdrType'], 'HDR10');
    expect(video['pixelAspectRatio'], {'width': 4, 'height': 3});
    expect(video['data3D'], {'currentPattern': 'side_side', 'typeLR': 'RL', 'originalPattern': 'top_bottom'});
  });
}
