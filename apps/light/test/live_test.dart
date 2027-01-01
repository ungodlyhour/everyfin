import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:light/src/live_rules.dart';
import 'package:light/src/player/av_capabilities.dart';
import 'package:light/src/player/av_player.dart';
import 'package:light/src/player/av_keys.dart';
import 'package:test/test.dart';

import '../../../packages/core/test/adapters.dart';
import '../../../packages/core/test/fakes.dart';
import '../../../packages/core/test/growing_session_test.dart' show FakeRelay;
import 'player/fake_av_play.dart';

void main() {
  final start = DateTime.utc(2026, 10, 25, 0, 30);

  test('A long list keeps one spare channel each way and fetches the next rows in groups', () {
    LiveWindow window(int top) => LiveWindow(top, 300, start, width: 1350);
    expect(window(0).kept, orderedEquals(List.generate(9, (i) => i)));
    expect(window(292).kept, orderedEquals(List.generate(9, (i) => i + 291)));
    for (var i = 0; i <= 292; i++) {
      final view = window(i);
      expect(view.kept.length, lessThanOrEqualTo(10));
      expect(view.ahead.length, lessThanOrEqualTo(25));
      expect(view.ahead, containsAll(view.kept));
      expect(view.ahead.first, greaterThanOrEqualTo(0));
      expect(view.ahead.last, lessThan(300));
    }
    expect(window(20).ahead, orderedEquals(window(21).ahead));
    expect(window(0).end.difference(start), guideSpan);
  });

  test('A one-minute bulletin between two long programmes still has its own box', () {
    final window = LiveWindow(0, 3, start, width: 1350);
    DateTime at(int minute) => start.add(Duration(minutes: minute));
    Programme show(int from, int to) =>
        Programme(id: '$from', channelId: 'a', name: 'News', start: at(from), end: at(to));
    final cells = fillWithCells(
      [show(-20, 30), show(30, 31), show(31, 160)],
      start: at(-180),
      end: at(300),
      step: guideGapStep,
    );
    expect(window.visible(cells).map((box) => (box.left, box.width)), [(0, 270), (270, 9), (279, 1071)]);
    expect(window.x(at(45)), 405);
    expect(window.x(at(150)), window.width);
    expect(window.visible([GuideCell(start: start, end: start.add(const Duration(seconds: 1)))]).single.width, 1);
  });

  test('A channel has the buttons of the other apps, and after a failure the first one tries again', () {
    List<LiveButton> buttons({required bool failed}) => liveButtons(
      failed: failed,
      previous: true,
      behind: true,
      isRecording: true,
      record: true,
      audio: true,
      subtitles: true,
      favorite: true,
    );
    expect(buttons(failed: false), [...LiveButton.values.skip(1)]);
    expect(buttons(failed: true), [
      LiveButton.retry,
      LiveButton.channels,
      LiveButton.number,
      LiveButton.last,
      LiveButton.fromStart,
      LiveButton.record,
      LiveButton.guide,
      LiveButton.favorite,
    ]);
    expect(liveButtons(failed: false, previous: false, behind: false), [
      LiveButton.pause,
      LiveButton.channels,
      LiveButton.number,
      LiveButton.guide,
      LiveButton.more,
    ]);
  });

  test('A held channel key keeps stepping and the number keys include the separator', () async {
    final keys = AvKeys();
    final steps = <int>[];
    final tracks = <ControlButton>[];
    final digits = <String>[];
    keys.channels.listen(steps.add);
    keys.presses.listen((request) => tracks.add((request as ControlPress).button));
    keys.digits.listen(digits.add);
    keys
      ..press('ChannelUp')
      ..press('ChannelUp', repeat: true)
      ..press('ChannelDown')
      ..press('MediaTrackNext')
      ..press('MediaTrackPrevious')
      ..press('1')
      ..press('Minus')
      ..press('2');
    await pumpEventQueue();
    expect(steps, [1, 1, -1]);
    expect(tracks, [ControlButton.next, ControlButton.previous]);
    expect(digits, ['1', '-', '2']);
  });

  test('Pause, rewind and Go to live use one tuner and leaving returns it once', () async {
    final server = FakeServer({
      'POST /Items/news/PlaybackInfo': {
        'PlaySessionId': 'session',
        'MediaSources': [
          {
            'Id': 'source',
            'IsInfiniteStream': true,
            'LiveStreamId': 'stream',
            'TranscodingUrl': '/Videos/news/master.m3u8',
            'MediaStreams': [
              {'Type': 'Video', 'Index': 0, 'Codec': 'h264', 'Width': 720, 'Height': 576},
              {'Type': 'Audio', 'Index': 1, 'Codec': 'aac'},
            ],
          },
        ],
      },
      'POST /Sessions/Playing': 204,
      'POST /Sessions/Playing/Progress': 204,
      'POST /Sessions/Playing/Stopped': 204,
    });
    final client = server.client();
    final log = MemoryLogger();
    final tv = FakeAvPlay()..window = '0|60000';
    final av = AvPlayer(tv);
    final list = FakeRelay()..seconds = List.filled(10, 3);
    var now = start;
    final playback = Playback(
      client: client,
      logger: log,
      player: av,
      files: FakeFiles({}),
      background: testBackground,
      reporter: PlaybackReporter(client: client, logger: log, queue: PlayQueue(), now: () => now),
      planner: AvPlanner(
        client: client,
        player: av,
        findCapabilities: () => const AvCapabilities(platform: '5.5').playback,
      ),
      relay: list,
      now: () => now,
    );
    await playback.start(BaseItemDto.of(id: 'news', type: BaseItemKind.tvChannel, mediaType: MediaType.video));
    expect(playback.state.value.isLive, isTrue);
    expect(tv.urls.single, contains('live.m3u8'));
    tv.move(15000);
    await playback.tick();
    await playback.pause();
    expect(tv.state, State.paused);
    now = now.add(const Duration(seconds: 30));
    list.seconds = List.filled(20, 3);
    await playback.tick();
    await pumpEventQueue();
    await playback.tick();
    await playback.seekTo(const Duration(seconds: 6));
    expect(tv.seeks.last, 6000);
    expect(playback.isBehind, isTrue);
    await playback.catchUp();
    await playback.play();
    expect(tv.state, State.playing);
    expect(tv.seeks.last, 60000 - growingLiveDistance.inMilliseconds);
    expect(tv.urls, hasLength(1));
    await playback.suspend();
    await playback.stop();
    await playback.reported;
    expect(tv.state, State.none);
    expect(tv.invalid, isEmpty);
    expect(server.to('/LiveStreams/Close'), isEmpty);
    expect(server.to('/Sessions/Playing/Stopped').map((r) => (r.body as Map)['LiveStreamId']), ['stream']);
  });
}
