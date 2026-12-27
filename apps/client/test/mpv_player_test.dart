import 'package:client/platform/shared/mpv/mpv.dart';
import 'package:client/platform/shared/mpv/mpv_player.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'players/memory_screen.dart';

/// Does all it is told, and says only what a test has it say.
class _PretendMpv implements Mpv {
  @override
  void Function(MpvEvent event)? onEvent;

  @override
  void watch(String name) {}

  @override
  Future<int> load(Uri uri, {required Map<String, String> options}) async => 1;

  @override
  Future<void> command(List<String> words) async {}

  @override
  Future<void> set(String name, Object value) async {}

  final answers = <String, String>{};

  @override
  Future<String?> get(String name) async => answers[name];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('says how much of what it played is still there', () async {
    final mpv = _PretendMpv();
    final session = await MpvPlayer(mpv, screen: NoScreen(), logger: MemoryLogger()).open(Uri.parse('http://film'));
    Future<Duration?> ask({String? cache, String? place}) async {
      mpv.answers
        ..clear()
        ..addAll({'demuxer-cache-state': ?cache, 'time-pos': ?place});
      return (await session.getArrival()).kept;
    }

    const cache = '{"seekable-ranges":[{"start":5.0,"end":9.5},{"start":288.25,"end":360.0}],"eof":false}';
    expect(await ask(cache: cache, place: '300.0'), const Duration(milliseconds: 11750));
    expect(
      await ask(cache: cache, place: '100.0'),
      isNull,
      reason: 'it has nothing from there',
    );
    expect(await ask(cache: cache), isNull);
    expect(await ask(cache: '{}', place: '300.0'), isNull);
    expect(await ask(place: '300.0'), isNull);
  });

  group('at the end of a film of 20 seconds whose connection broke off', () {
    late _PretendMpv mpv;
    late Future<PlayerEvent> sut;

    void loadUntil(String? seconds) => mpv.onEvent!(MpvChanged('demuxer-cache-time', seconds));

    setUp(() async {
      mpv = _PretendMpv();
      final session = await MpvPlayer(mpv, screen: NoScreen(), logger: MemoryLogger()).open(Uri.parse('http://film'));
      sut = session.events.first;
      final opening = session.prepare();
      await pumpEventQueue();
      mpv.onEvent!(const MpvStarted(1));
      mpv.onEvent!(const MpvLanded());
      await opening;
      await session.play();
      mpv.onEvent!(const MpvChanged('duration', '20.021'));
      mpv.onEvent!(const MpvSaid('ffmpeg', 'http: Stream ends prematurely', isError: true));
    });

    test('it is over when the rest came after all', () async {
      loadUntil('19.988');
      mpv.onEvent!(const MpvEnded(1, MpvEnd.reached, null));

      expect(await sut, isA<PlayerEnded>());
    });

    test('it is over as well when mpv has forgotten by then how far it was', () async {
      loadUntil('19.988');
      loadUntil(null);
      mpv.onEvent!(const MpvEnded(1, MpvEnd.reached, null));

      expect(await sut, isA<PlayerEnded>());
    });

    test('it failed when the rest never came', () async {
      loadUntil('10');
      loadUntil(null);
      mpv.onEvent!(const MpvEnded(1, MpvEnd.reached, null));

      expect(await sut, isA<PlayerFailed>());
    });

    test('it failed when nothing came of the place someone jumped to', () async {
      loadUntil('19.988');
      mpv.onEvent!(const MpvJumped());
      loadUntil(null);
      mpv.onEvent!(const MpvEnded(1, MpvEnd.reached, null));

      expect(await sut, isA<PlayerFailed>());
    });
  });
}
