import 'dart:async';

import 'package:client/platform/android/host_google_cast.dart';
import 'package:client/platform/android/joint_cast_search.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart' show FakeCastSearch;

const _channel = MethodChannel('client/google_cast');
const _devices = EventChannel('client/google_cast_search');
const _den = (
  id: 'den',
  name: 'Den',
  model: 'Chromecast',
  address: '192.168.1.7',
  port: 8009,
  hasPicture: true,
  fcast: null,
  playing: 'A film',
);
const _page = [
  everyfinCastPage,
  ['urn:x-cast:com.google.cast.media', 'urn:x-cast:org.everyfin.cast'],
];

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final isRefused = throwsA(isA<CastFailure>().having((failure) => failure.kind, 'kind', CastFailureKind.refused));

  /// What Google's code was asked for, and what it answers.
  late List<List<Object?>> asked;
  late Map<String, FutureOr<Object?> Function()> answers;
  late MockStreamHandlerEventSink google;
  late List<CastSaying> said;
  late List<CastChange> changes;
  late HostGoogleCast sut;

  setUp(() {
    asked = [];
    answers = {
      'find': () => true,
      'start': () => {
        'wasThere': true,
        'loudness': {'level': 0.5, 'isMuted': false},
      },
      'say': () => true,
      'setVolume': () => true,
      'setMuted': () => true,
      'end': () => true,
      'leave': () => null,
      'quit': () => null,
    };
    said = [];
    changes = [];
    sut = HostGoogleCast();
    messenger
      ..setMockMethodCallHandler(_channel, (call) async {
        asked.add([call.method, call.arguments]);
        return answers[call.method]!();
      })
      ..setMockStreamHandler(
        _devices,
        MockStreamHandler.inline(
          onListen: (page, sink) {
            asked.add(['search', page]);
            google = sink;
          },
          onCancel: (_) => asked.add(['stop']),
        ),
      );
  });
  tearDown(() {
    messenger
      ..setMockMethodCallHandler(_channel, null)
      ..setMockStreamHandler(_devices, null);
  });

  Future<GoogleSession> start() =>
      sut.start(_den, limit: const Duration(seconds: 10), onSaid: said.add, onChanged: changes.add);

  Future<void> tell(String what, Object? how) =>
      messenger.handlePlatformMessage(_channel.name, _channel.codec.encodeMethodCall(MethodCall(what, how)), (_) {});

  Map<String, Object?> newDevice(String id, {String name = 'Kitchen', String? address = '192.168.1.8'}) => {
    'id': id,
    'name': name,
    'model': 'Chromecast',
    'address': address,
    'port': 8009,
    'hasPicture': true,
  };

  test('asks nothing of Google before somebody wants something', () => expect(asked, isEmpty));

  test('says what Google is to find, and for how long', () async {
    await sut.find(_den, limit: const Duration(seconds: 5));

    expect(asked, [
      [
        'find',
        {'page': _page, 'id': 'den', 'limit': 5000},
      ],
    ]);
  });

  test('says so when Google does not find it', () async {
    answers['find'] = () => false;

    await expectLater(sut.find(_den, limit: const Duration(seconds: 5)), isRefused);
  });

  test('takes an error of Google for a no', () async {
    PlatformException fail() => throw PlatformException(code: 'error');
    answers.updateAll((_, _) => fail);

    await expectLater(sut.find(_den, limit: const Duration(seconds: 5)), isRefused);
    await expectLater(start(), isRefused);
    await sut.quit();
  });

  group('a session', () {
    test('knows whether the page was there, and how loud it is', () async {
      final session = await start();
      expect(session.volume, (level: 0.5, isMuted: false));
      await tell('loudness', {'level': 0.25, 'isMuted': true});

      expect(session.wasThere, isTrue);
      expect(session.volume, (level: 0.25, isMuted: true));
      expect(changes, [CastChange.volume]);
    });

    test('says so when it does not begin', () async {
      answers['start'] = () => null;

      await expectLater(start(), isRefused);
      await tell('change', 'cleared');

      expect(changes, isEmpty);
    });

    test('hears the page, also words that nobody can read', () async {
      await start();
      for (final words in ['{"type":"state"}', 'nonsense', '[1]']) {
        await tell('said', {'namespace': everyfinNamespace, 'words': words});
      }

      expect(said.map((saying) => saying.words), [
        {'type': 'state'},
        null,
        null,
      ]);
    });

    test('says how the device is', () async {
      await start();
      for (final change in ['away', 'back', 'cleared', 'lost']) {
        await tell('change', change);
      }

      expect(changes, [CastChange.away, CastChange.back, CastChange.cleared, CastChange.lost]);
    });

    test('says something to the page, and fails when that does not get there', () async {
      final session = await start();
      await session.say(everyfinNamespace, {'type': 'hello'});
      answers['say'] = () => false;

      await expectLater(session.say(everyfinNamespace, {'type': 'hello'}), isRefused);

      expect(asked.last, [
        'say',
        {'namespace': everyfinNamespace, 'words': '{"type":"hello"}'},
      ]);
    });

    test('is over once it is left, and says nothing to the next one', () async {
      final session = await start();
      session.leave();
      final next = await start();
      asked.clear();
      session.leave();

      await expectLater(session.setVolume(1), isRefused);
      await tell('change', 'away');
      await next.setMuted(isMuted: true);

      expect(asked, [
        ['setMuted', true],
      ]);
      expect(changes, [CastChange.away]);
    });

    test('that comes after the next one was asked for counts for nothing', () async {
      final slow = Completer<Object?>();
      answers['start'] = () => slow.future;
      final first = expectLater(start(), isRefused);
      answers['start'] = () => {'wasThere': false, 'loudness': null};
      final next = await start();
      slow.complete({'wasThere': true, 'loudness': null});
      await first;
      expect(next.volume, isNull);
      await next.end();

      expect(asked.last.first, 'end');
    });
  });

  test('looking for FCast alone never starts Google', () async {
    final own = FakeCastSearch();
    final search = JointCastSearch(own, sut).search(onlyFCast: true).listen(null);
    await pumpEventQueue();
    expect(own.onlyFCast, isTrue);
    expect(asked, isEmpty);
    await search.cancel();
    expect(own.isRunning, isFalse);
  });

  group('the list', () {
    late FakeCastSearch own;
    late List<List<String>> heard;
    late StreamSubscription<Object?> listening;

    setUp(() async {
      own = FakeCastSearch();
      heard = [];
      listening = JointCastSearch(own, sut).search().listen((there) => heard.add([for (final one in there) one.name]));
      await pumpEventQueue();
    });
    tearDown(() => listening.cancel());

    test('has each device once, as we have found it', () async {
      own.show([_den]);
      await pumpEventQueue();
      google.success([newDevice('den', name: 'Another name'), newDevice('kitchen'), newDevice('attic', address: null)]);
      await pumpEventQueue();

      expect(heard, [
        ['Den'],
        ['Den', 'Kitchen'],
      ]);
    });

    test('has what we have found when Google fails', () async {
      google.error(code: 'error');
      own.show([_den]);
      await pumpEventQueue();

      expect(heard, [
        ['Den'],
      ]);
    });

    test('is asked for exactly as long as somebody looks', () async {
      expect(asked, [
        ['search', _page],
      ]);

      await listening.cancel();

      expect(asked.last, ['stop']);
      expect(own.isRunning, isFalse);
    });
  });

  test('tells Google when nobody wants any of it any more', () async {
    await sut.quit();

    expect(asked.single.first, 'quit');
  });
}
