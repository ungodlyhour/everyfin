import 'dart:async';
import 'dart:convert';

import 'package:client/constants.dart';
import 'package:client/platform/webos/player_library.dart';
import 'package:client/platform/webos/service_films.dart';
import 'package:client/platform/webos/tv_services.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'tv_bus.dart';

const _service = 'com.webos.media';
const _events = '$_service/subscribe';

/// The library of a TV, which has films or lacks something that they need.
class _Library implements Films {
  _Library({this.lack});

  final String? lack;
  final calls = <FilmCall>[];
  late FilmTold _tell;

  @override
  void listen(FilmTold onTold) => _tell = onTold;

  @override
  void ask(int number, FilmCall call, {required int place, String text = '', String options = '', int value = 0}) {
    calls.add(call);
    _tell(place, number, lack == null ? 0 : FilmAnswer.tooOld, Duration.zero, lack);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TvBus bus;
  late ServiceFilms service;
  late List<String> events;
  late MemoryLogger logger;

  setUp(() {
    bus = TvBus();
    logger = MemoryLogger();
    const yes = {'returnValue': true, 'errorCode': 0, 'errorText': 'No Error', 'mediaId': '_1'};
    for (final method in const [
      ...['load', 'subscribe', 'notifyForeground', 'setSubtitleEnable', 'play', 'pause', 'seek', 'setPlayRate'],
      ...['selectTrack', 'setVolume', 'unload'],
    ]) {
      bus.answers['$_service/$method'] = yes;
    }
    service = ServiceFilms(TvServices(logger), appId: 'org.everyfin', logger: logger);
    events = [];
  });

  FilmLibrary make({Films? library, bool isServiceWanted = false}) => FilmLibrary(
    FilmsOfTv(
      library: library ?? _Library(lack: 'no NDL_MediaSetPlayer'),
      service: service,
      logger: MemoryLogger(),
      isServiceWanted: isServiceWanted,
    ),
    logger: logger,
  );

  /// The film with that [id] in the first place, which has begun to play where nothing else is said.
  Future<void> begin(
    FilmLibrary sut, {
    String id = '_1',
    bool isPlaying = true,
    List<String> sounds = const ['aac', 'aac'],
  }) async {
    bus.answers['$_service/load'] = {'returnValue': true, 'mediaId': id};
    final place = await sut.take('window', events.add);
    await sut.ask(FilmCall.load, place: place, text: 'http://a/film.mkv', options: '{"option":{"windowId":"window"}}');
    await pumpEventQueue();
    for (final event in <Map<String, Object?>>[
      {
        'audioInfo': {'track': 0},
      },
      {
        'sourceInfo': {
          'programInfo': [
            {
              'audioTrackInfo': [
                for (final codec in sounds) {'codec': codec},
              ],
            },
          ],
        },
      },
      {
        'loadCompleted': {'mediaId': id},
      },
      if (isPlaying)
        {
          'playing': {'mediaId': id},
        },
    ]) {
      await bus.say(_events, event);
    }
  }

  Future<FilmLibrary> load({Films? library, bool isPlaying = true, List<String> sounds = const ['aac', 'aac']}) async {
    final sut = make(library: library);
    await begin(sut, isPlaying: isPlaying, sounds: sounds);
    return sut;
  }

  Map<String, Object?> about(String method) => bus.questionsFor('$_service/$method').single;

  test('leaves films to the library of a TV that has all that they need', () async {
    final library = _Library();
    final sut = make(library: library);

    await sut.ask(FilmCall.load, place: await sut.take('window', (_) {}));

    expect(library.calls, [FilmCall.take, FilmCall.load]);
    expect(bus.asked, isEmpty);
  });

  test('has the service play them where the library lacks something, and asks that one no more', () async {
    final library = _Library(lack: 'no NDL_MediaSetPlayer');
    final sut = await load(library: library);
    await sut.ask(FilmCall.play, place: 0);
    await sut.ask(FilmCall.seek, place: 0, value: 61000);

    expect(library.calls, [FilmCall.take]);
    expect(about('load'), {
      'uri': 'http://a/film.mkv',
      'type': 'media',
      'payload': {
        'option': {'windowId': 'window'},
      },
    });
    expect(about('seek'), {'mediaId': '_1', 'position': 61000});
    expect(about('notifyForeground'), {'connectionId': '_1'});
    expect({for (final question in bus.asked) question.name}, {'com.webos.media.client.org.everyfin.0'});
    expect(events.map(jsonDecode), contains(containsPair('loadCompleted', {'mediaId': '_1'})));
  });

  test('has it play them on any TV when somebody wants to try that', () async {
    final library = _Library();

    await make(library: library, isServiceWanted: true).take('window', (_) {});

    expect(library.calls, isEmpty);
  });

  test('says that the TV is too old where that service may not be asked either', () async {
    bus.answers.remove('$_service/load');
    final sut = make();
    final place = await sut.take('window', (_) {});

    await expectLater(
      sut.ask(FilmCall.load, place: place, options: '{}'),
      throwsA(
        isA<SystemTooOld>().having(
          (error) => error.reason,
          'reason',
          allOf(contains('NDL_MediaSetPlayer'), contains('Denied')),
        ),
      ),
    );
  });

  test('takes a no of the service itself for one about this film', () async {
    bus.answers['$_service/load'] = {'returnValue': false, 'errorCode': 1, 'errorText': 'full', 'mediaId': ''};
    final sut = make();
    final place = await sut.take('window', (_) {});

    await expectLater(sut.ask(FilmCall.load, place: place, options: '{}'), throwsA(isA<FilmRefusal>()));
    await sut.release(place);

    expect(bus.questionsFor('$_service/unload'), isEmpty);
    expect(sut.isEmpty, isTrue);
  });

  test('fails when nothing can be heard of the film', () async {
    bus.answers.remove(_events);
    await load(isPlaying: false);

    expect(events.map(jsonDecode).first, containsPair('error', containsPair('errorText', 'Denied method call')));
  });

  test('has the TV draw no subtitles of its own', () async {
    await load();

    expect(about('setSubtitleEnable'), {'mediaId': '_1', 'enable': false});
  });

  test('knows where the film is between two times that the service says, and while it stands still', () async {
    final sut = await load();
    Future<int> locate() => sut.ask(FilmCall.position, place: 0);
    Future<void> wait() => Future<void>.delayed(const Duration(milliseconds: 120));
    await sut.ask(FilmCall.speed, place: 0, value: 2000);
    await bus.say(_events, {'currentTime': 5000});
    await wait();
    expect(await locate(), inInclusiveRange(5240, 6500));

    await sut.ask(FilmCall.pause, place: 0);
    final place = await locate();
    await wait();
    expect(await locate(), place);

    await bus.say(_events, {'playing': <String, Object?>{}});
    await bus.say(_events, {'bufferingStart': <String, Object?>{}});
    final still = await locate();
    await wait();
    expect(await locate(), still);

    await bus.say(_events, {'bufferingEnd': <String, Object?>{}});
    await wait();
    expect(await locate(), greaterThan(still));
  });

  test('goes no further by itself than a second after the last time that it heard', () async {
    final sut = await load();
    await bus.say(_events, {
      'currentTime': {'currentTime': 5000},
    });
    await Future<void>.delayed(const Duration(milliseconds: 1300));

    expect(await sut.ask(FilmCall.position, place: 0), 6000);
  });

  group('chooses a sound', () {
    test('by its number, as long as all are of one kind', () async {
      final sut = await load();
      await sut.ask(FilmCall.sound, place: 0, value: 1);
      await sut.ask(FilmCall.sound, place: 0);

      expect(bus.questionsFor('$_service/selectTrack'), [
        {'mediaId': '_1', 'type': 'audio', 'index': 1},
        {'mediaId': '_1', 'type': 'audio', 'index': 0},
      ]);
    });

    test('by its number where the TV does not say in its usual way which there are', () async {
      final sut = await load();
      await bus.say(_events, {
        'sourceInfo': {
          'programInfo': [
            {
              'audioTrackInfo': ['aac', 'aac'],
            },
          ],
        },
      });

      expect(await sut.ask(FilmCall.sound, place: 0, value: 1), 0);
    });

    test('and does not guess among several kinds, but for the one that plays already', () async {
      final sut = await load(sounds: ['aac', 'vorbis', 'aac', 'vorbis']);
      await sut.ask(FilmCall.sound, place: 0);

      await expectLater(sut.ask(FilmCall.sound, place: 0, value: 1), throwsA(isA<FilmRefusal>()));
      expect(bus.questionsFor('$_service/selectTrack'), isEmpty);
    });
  });

  test('makes only its own films louder', () async {
    await load();

    expect(service.changeVolume('_other', 0.5), isFalse);
    expect(service.changeVolume('_1', 0.5), isTrue);
    expect(about('setVolume'), {'mediaId': '_1', 'volume': 50});
  });

  test('has a film go, and no longer listens to it', () async {
    final sut = await load();
    final going = sut.release(0);
    await pumpEventQueue();
    expect(sut.isEmpty, isFalse);

    await bus.say(_events, {
      'unloadCompleted': {'mediaId': '_1'},
    });
    await going;

    expect(sut.isEmpty, isTrue);
    expect(bus.isFollowed(_events), isFalse);
  });

  testWidgets('has a film go as well that the service only has minutes after the app gave up', (tester) async {
    final answer = Completer<void>();
    bus.late['$_service/load'] = answer.future;
    final sut = make();
    final place = await sut.take('window', (_) {});
    final asked = expectLater(sut.ask(FilmCall.load, place: place, options: '{}'), throwsA(isA<PlayerException>()));
    await tester.pump(filmCallLimit);
    await asked;
    final going = sut.release(place);
    await tester.pump(const Duration(minutes: 5));
    await going;
    expect(bus.questionsFor('$_service/unload'), isEmpty);
    expect(sut.isEmpty, isFalse);

    answer.complete();
    await tester.pump(const Duration(milliseconds: 1));
    expect(about('unload'), {'mediaId': '_1'});
    expect(sut.isEmpty, isFalse);

    await tester.pump(const Duration(seconds: 3));
    expect(sut.isEmpty, isTrue);
  });

  test('no longer listens to a film that the bus did not let it end, because that ends one as well', () async {
    final sut = await load();
    bus.answers.remove('$_service/unload');
    final going = sut.release(0);
    await pumpEventQueue();
    expect(bus.isFollowed(_events), isFalse);
    expect(sut.isEmpty, isFalse);

    await going;

    expect(sut.isEmpty, isTrue);
    expect(logger.lines, contains(contains('Denied method call')));
  });

  testWidgets('keeps the place of a film until a TV that was silent about its end says anything again', (tester) async {
    final answer = Completer<void>();
    final sut = make();
    final loading = begin(sut);
    await tester.pump(const Duration(seconds: 1));
    await loading;
    bus.late['$_service/unload'] = answer.future;
    final going = sut.release(0);
    await tester.pump(const Duration(minutes: 5));
    await going;
    expect(bus.isFollowed(_events), isFalse);
    expect(sut.isEmpty, isFalse);

    // It has done as it was told, and by now it knows no such film.
    bus.answers['$_service/unload'] = {'returnValue': false, 'errorCode': 1, 'errorText': 'none', 'mediaId': '_1'};
    answer.complete();
    await tester.pump(const Duration(milliseconds: 1));

    expect(bus.patient, contains('$_service/unload'));
    expect(sut.isEmpty, isTrue);
  });

  test('says no more of a refusal than anybody may read', () async {
    final sut = await load();
    bus.answers['$_service/unload'] = {'returnValue': false, 'errorText': 'http://a/film.mkv?api_key=secret'};

    await sut.release(0);

    expect(logger.lines, contains(contains('did not let film 0 go')));
    expect(logger.lines, isNot(contains(contains('secret'))));
  });

  test('counts a film as gone although the TV never says so', () async {
    final sut = await load();

    await sut.release(0);

    expect(sut.isEmpty, isTrue);
  });

  test('counts a film as gone that the service does not know', () async {
    final sut = await load();
    bus.answers['$_service/unload'] = {'returnValue': false, 'errorCode': 1, 'errorText': 'none', 'mediaId': '_1'};
    final watch = Stopwatch()..start();

    await sut.release(0);

    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    expect(sut.isEmpty, isTrue);
  });

  group('leaves the next film in a place alone when a late answer comes', () {
    /// A film has gone while the TV thought about a question, and `_2` is where it was.
    Future<FilmLibrary> follow(String method, Future<void> Function(FilmLibrary sut) ask) async {
      final answer = Completer<void>();
      final sut = await load();
      bus.late['$_service/$method'] = answer.future;
      final asked = ask(sut);
      final going = sut.release(0);
      await pumpEventQueue();
      await bus.say(_events, {
        'unloadCompleted': {'mediaId': '_1'},
      });
      await begin(sut, id: '_2');
      await bus.say(_events, {'currentTime': 5000});
      answer.complete();
      await (asked, going).wait;
      return sut;
    }

    for (final (method, call, value) in [('pause', FilmCall.pause, 0), ('setPlayRate', FilmCall.speed, 2000)]) {
      test('to "$method"', () async {
        final sut = await follow(method, (sut) => sut.ask(call, place: 0, value: value));
        await Future<void>.delayed(const Duration(milliseconds: 1100));

        expect(await sut.ask(FilmCall.position, place: 0), 6000);
      });
    }

    for (final (name, answer) in [
      ('that the service knows no such film', {'returnValue': false, 'mediaId': '_1'}),
      ('that nobody may ask', {'returnValue': false, 'errorText': 'Denied method call'}),
    ]) {
      test('to "unload", $name', () async {
        bus.answers['$_service/unload'] = answer;
        await follow('unload', (_) async {});

        expect(service.changeVolume('_2', 0.5), isTrue);
        expect(bus.isFollowed(_events), isTrue);
        expect(about('unload'), {'mediaId': '_1'});
      });
    }
  });

  for (final (name, answer, options) in [
    ('an answer that is none', ['yes'], '{}'),
    ('options that nobody can read', null, '{'),
  ]) {
    test('has the next film play after $name', () async {
      bus.answers['$_service/load'] = answer;
      final sut = make();
      final place = await sut.take('window', (_) {});
      await expectLater(sut.ask(FilmCall.load, place: place, options: options), throwsA(isA<FilmRefusal>()));
      await sut.release(place);
      expect(sut.isEmpty, isTrue);

      await begin(sut);

      expect(service.changeVolume('_1', 0.5), isTrue);
    });
  }
}
