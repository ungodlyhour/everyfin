import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:light/src/player/av_capabilities.dart';
import 'package:light/src/player/av_keys.dart';
import 'package:light/src/player/av_player.dart';
import 'package:test/test.dart';

import '../../../../packages/core/test/adapters.dart';
import '../../../../packages/core/test/fakes.dart';
import 'fake_av_play.dart';

const minute = Duration(minutes: 1);

class Film {
  Film({bool multiple = false, bool direct = true, bool hasLength = true}) {
    final source = {
      'Id': 'film',
      'Container': 'mp4',
      if (hasLength) 'RunTimeTicks': (minute * 3).inTicks,
      'SupportsDirectPlay': direct,
      'SupportsTranscoding': true,
      'DefaultAudioStreamIndex': 3,
      'TranscodingUrl': '/Videos/film/master.m3u8',
      'MediaStreams': [
        {'Type': 'Video', 'Index': 0, 'Codec': 'h264', 'Width': 1920, 'Height': 1080},
        if (multiple) {'Type': 'Audio', 'Index': 1, 'Codec': 'dts', 'Language': 'ger'},
        {'Type': 'Audio', 'Index': 3, 'Codec': 'aac', 'Language': 'eng'},
        if (multiple) {'Type': 'Audio', 'Index': 5, 'Codec': 'ac3', 'Language': 'fra'},
      ],
    };
    item = BaseItemDto({
      'Id': 'film',
      'MediaSources': [source],
    });
    server = FakeServer({
      'POST /Items/film/PlaybackInfo': {
        'PlaySessionId': 'session',
        'MediaSources': [source],
      },
      'POST /Sessions/Playing': 204,
      'POST /Sessions/Playing/Stopped': 204,
      'POST /Sessions/Playing/Progress': 204,
      'DELETE /Videos/ActiveEncodings': 204,
    });
    final client = server.client();
    final logger = MemoryLogger();
    final player = AvPlayer(tv);
    playback = Playback(
      client: client,
      logger: logger,
      files: FakeFiles({}),
      background: testBackground,
      reporter: PlaybackReporter(client: client, logger: logger, queue: PlayQueue()),
      player: player,
      planner: AvPlanner(
        client: client,
        player: player,
        findCapabilities: () => const AvCapabilities(platform: '5.5', uhd: true, hdr: true).playback,
      ),
      now: () => DateTime.utc(2020).add(clock.elapsed),
    );
  }

  final tv = FakeAvPlay();
  final clock = HeldTimers();
  late final FakeServer server;
  late final Playback playback;
  late final BaseItemDto item;

  List<Map<String, Object?>> get requests => [
    for (final r in server.to('/Items/film/PlaybackInfo')) r.body! as Map<String, Object?>,
  ];
}

void main() {
  for (final direct in [true, false]) {
    test(
      'A frozen ${direct ? "file" : "playlist"} gets one H.264/AAC conversion from the saved position, then a visible failure',
      () {
        final film = Film(direct: direct);
        final player = film.playback;
        return film.clock.run(() async {
          await player.start(film.item, from: minute);
          expect(player.state.value.phase, PlaybackPhase.playing);
          film.tv.move(0);
          await player.tick();
          expect(player.position.value, minute);
          await film.clock.elapse(AvSession.firstMovementLimit);
          expect(film.requests, hasLength(2));
          final request = film.requests.last;
          expect(request, containsPair('AllowVideoStreamCopy', false));
          expect(request, containsPair('AllowAudioStreamCopy', false));
          final profile = request['DeviceProfile'] as Map;
          final conversion = (profile['TranscodingProfiles'] as List).first;
          expect(conversion, containsPair('VideoCodec', 'h264'));
          expect(conversion, containsPair('AudioCodec', 'aac'));
          expect(conversion, containsPair('Container', 'ts'));
          expect(film.tv.urls.last, contains('main.m3u8'));
          expect(film.tv.seeks, [60000, 60000]);
          expect(player.position.value, minute);
          await film.clock.elapse(AvSession.firstMovementLimit);
          expect(player.state.value.phase, PlaybackPhase.failed);
          expect(player.state.value.problem, PlaybackProblem.unplayable);
          expect(player.position.value, minute);
          expect(film.requests, hasLength(2));
          expect(film.tv.state, State.none);
          expect(film.tv.invalid, isEmpty);
          await player.reported;
          final stops = film.server.to('/Sessions/Playing/Stopped');
          expect(stops.map((r) => (r.body as Map)['PositionTicks']), [minute.inTicks, minute.inTicks]);
        });
      },
    );
  }

  test('A film with no known length still gets the film timeout on a growing list', () {
    final film = Film(direct: false, hasLength: false);
    return film.clock.run(() async {
      await film.playback.start(film.item);
      expect(film.tv.urls.single, contains('live.m3u8'));
      await film.clock.elapse(AvSession.firstMovementLimit);
      expect(film.requests.last, containsPair('AllowVideoStreamCopy', false));
      expect(film.tv.urls, hasLength(2));
      await film.playback.stop();
    });
  });

  test('A false success at zero while resuming asks for conversion without saving zero', () async {
    final film = Film();
    film.tv.landing = 0;
    await film.playback.start(film.item, from: minute);
    expect(film.requests, hasLength(2));
    expect(film.requests.last, containsPair('AllowVideoStreamCopy', false));
    expect(film.playback.state.value.phase, PlaybackPhase.failed);
    expect(film.playback.position.value, minute);
    expect(film.tv.state, State.none);
  });

  test('A conversion that moves saves progress and the next opening starts normally', () {
    final film = Film();
    return film.clock.run(() async {
      final player = film.playback;
      await player.start(film.item);
      await film.clock.elapse(AvSession.firstMovementLimit);
      film.tv.move(3000);
      await player.tick();
      expect(player.position.value, const Duration(seconds: 3));
      await film.clock.elapse(AvSession.firstMovementLimit);
      expect(film.requests, hasLength(2));
      await player.stop();
      await player.start(film.item);
      expect(film.requests.last, containsPair('EnableDirectPlay', true));
      await player.stop();
    });
  });

  test('A file with missing DTS still selects French, then asks the server when the TV refuses a change', () async {
    final film = Film(multiple: true);
    final player = film.playback;
    await player.start(film.item);
    expect(film.requests, hasLength(1));
    await player.selectAudio(5);
    expect(film.tv.selections, [('AUDIO', 12)]);
    expect(film.requests, hasLength(1));
    film.tv.refuseTrack = true;
    await player.selectAudio(3);
    expect(film.requests.last, containsPair('EnableDirectPlay', false));
    expect(film.requests.last, containsPair('AudioStreamIndex', 3));
    expect(film.tv.urls.last, contains('main.m3u8'));
    await player.selectAudio(5);
    expect(film.requests, hasLength(3));
    expect(film.requests.last, containsPair('AudioStreamIndex', 5));
    expect(film.tv.invalid, isEmpty);
    await player.stop();
  });

  test('Ambiguous tracks before playback are chosen by the server', () async {
    final film = Film(multiple: true);
    film.tv.audio = 12;
    film.tv.tracks.removeWhere((track) => track.index == 6);
    await film.playback.start(film.item);
    expect(film.requests.last, containsPair('EnableDirectPlay', false));
    expect(film.requests, hasLength(2));
    expect(film.tv.invalid, isEmpty);
    await film.playback.stop();
  });

  test('Without a known decoder only 1080p AVC up to level 4.1 is offered', () {
    for (final platform in [null, 'unknown', '2.3', '5.50']) {
      final capabilities = AvCapabilities(platform: platform, uhd: true, hdr: true).playback;
      final video = capabilities.video.single;
      expect((video.codec, video.maxWidth, video.maxHeight, video.maxLevel), ('h264', 1920, 1080, 41));
      expect(capabilities.hdr, isEmpty);
      expect(capabilities.audioCodecs, ['aac', 'ac3', 'eac3']);
      expect(capabilities.pictureShapes, [PictureShape.fit, PictureShape.stretch]);
      expect(capabilities.canSeekGrowing, isTrue);
      expect(capabilities.hasQualities || capabilities.isGapless || capabilities.isReported, isFalse);
    }
  });

  test('The 2020 platform adds HEVC, bounded by the actual panel and its HDR answer', () {
    for (final platform in ['3.0', '4.0', '5.0']) {
      expect(AvCapabilities(platform: platform).playback.segmentVideoCodecs, ['h264', 'hevc']);
    }
    final basic = const AvCapabilities(platform: '5.5').playback;
    expect(basic.segmentVideoCodecs, ['h264', 'hevc']);
    expect(basic.video.last.maxWidth, 1920);
    expect(basic.hdr, isEmpty);
    final large = const AvCapabilities(platform: '5.5.0', uhd: true, hdr: true).playback;
    expect(large.video.last.maxWidth, 3840);
    expect(large.video.last.ranges, contains(VideoRangeType.hdr10));
    expect(large.audioCodecs, isNot(contains('dts')));
    expect(large.segmentVideoCodecs, ['h264', 'hevc']);
  });

  test('Only an echo of the same press or a held key is dropped, in either order', () async {
    var now = Duration.zero;
    final keys = AvKeys(now: () => now);
    final digits = <String>[];
    final buttons = <ControlButton>[];
    final skips = <Duration>[];
    keys.digits.listen(digits.add);
    keys.presses.listen((request) {
      if (request is ControlPress) buttons.add(request.button);
      if (request is ControlSkip) skips.add(request.by);
    });
    expect(keys.press('ArrowRight'), isFalse);
    keys
      ..press('MediaPlayPause')
      ..press('MediaPause', media: true)
      ..press('MediaPlay', media: true)
      ..press('MediaPlay')
      ..press('MediaPause')
      ..press('MediaStop')
      ..press('MediaStop', repeat: true)
      ..press('MediaFastForward')
      ..press('MediaRewind')
      ..press('1')
      ..press('MediaFastForward', media: true)
      ..press('MediaRewind', media: true)
      ..press('1', repeat: true)
      ..press('1');
    now += const Duration(seconds: 1);
    keys.press('1', media: true);
    await pumpEventQueue();
    expect(buttons, [ControlButton.playPause, ControlButton.play, ControlButton.pause, ControlButton.stop]);
    expect(skips, [defaultSkipForward, -defaultSkipBack]);
    expect(digits, ['1', '1', '1']);
  });
}
