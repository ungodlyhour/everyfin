import 'package:core/core.dart';
import 'package:test/test.dart';

import 'playback_test.dart' show TestContext;

const _second = Duration(seconds: 1);

/// Has room for 26 seconds of most films, and for less of a large one.
const _capabilities = PlaybackCapabilities(
  containers: ['mov', 'mp4'],
  video: [VideoSupport(codec: 'h264', maxLevel: 51)],
  audioCodecs: ['aac', 'ac3'],
  segmentFormat: SegmentFormat.ts,
  segmentVideoCodecs: ['h264'],
  segmentAudioCodecs: ['aac'],
  room: (bytes: 46000000, length: Duration(seconds: 26), pieces: Duration(seconds: 19)),
);

void main() {
  group('something small may come over the line that is not needed yet', () {
    for (final (what, bitrate, buffered, after, canSpare) in [
      ('once plenty of the video waits', 20000000, 12, 8, true),
      ('not while the line hardly carries it', 20000000, 6, 8, false),
      ('once the player is nearly full of a large one', 80000000, 4, 8, true),
      ('not while a large one hardly comes', 80000000, 3, 8, false),
      ('not while it begins', 20000000, 20, 3, false),
    ]) {
      test(what, () async {
        final ctx = TestContext(bitrate: bitrate, capabilities: _capabilities);
        await ctx.sut.start(ctx.item);
        ctx.player.current.arrival = Arrival(received: 1000, buffered: _second * buffered);

        for (var second = 0; second < after; second++) {
          await ctx.advance(_second);
        }

        expect(ctx.sut.canSpare, canSpare);
      });
    }

    test('not when nobody knows how much waits', () async {
      final ctx = TestContext(capabilities: _capabilities);
      await ctx.sut.start(ctx.item);

      await ctx.advance(_second * 8);

      expect(ctx.sut.canSpare, isFalse);
    });

    test('not after a jump until it is known how much waits there', () async {
      final ctx = TestContext(bitrate: 20000000, capabilities: _capabilities);
      await ctx.sut.start(ctx.item);
      ctx.player.current.arrival = Arrival(received: 1000, buffered: _second * 20);
      await ctx.advance(_second * 8);
      await ctx.advance(_second);
      final said = <bool>[];
      ctx.sut.position.listen((_) => said.add(ctx.sut.canSpare));
      expect(ctx.sut.canSpare, isTrue);

      final jump = ctx.sut.seekTo(_second * 600);
      expect(said, [false]);
      await jump;
      expect(ctx.sut.canSpare, isFalse);

      ctx.player.current.arrival = Arrival(received: 1000, buffered: _second * 2);
      await ctx.advance(_second);
      expect(ctx.sut.canSpare, isFalse);

      ctx.player.current.arrival = Arrival(received: 1000, buffered: _second * 20);
      await ctx.advance(_second);
      expect(ctx.sut.canSpare, isTrue);
    });

    test('not when nothing plays', () => expect(TestContext().sut.canSpare, isFalse));
  });
}
