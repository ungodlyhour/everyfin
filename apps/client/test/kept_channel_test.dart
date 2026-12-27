import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'live_tv_server.dart';

const _key = 's1/u1/open_channel';
const _tunesIn = {
  'POST /Items/c1/PlaybackInfo': {
    'PlaySessionId': 'session1',
    'MediaSources': [
      {'Id': 'live1', 'LiveStreamId': 'tuner1', 'TranscodingUrl': '/videos/c1/live.m3u8'},
    ],
  },
  'POST /Sessions/Playing/Progress': 204,
};

void main() {
  testWidgets('a channel that was open when the app ended goes back at the next start', (tester) async {
    final ctx = TestContext(tester, {
      'DELETE /Videos/ActiveEncodings': 204,
      'POST /Sessions/Playing/Stopped': 204,
      'GET /Sessions': [
        {
          'UserId': 'u1',
          'Client': 'test',
          'PlayState': {'MediaSourceId': 'live1', 'IsPaused': false},
          'NowPlayingItem': newChannel(1),
        },
      ],
    });
    await ctx.platform.store.write(
      _key,
      '{"liveStreamId":"tuner1","playSessionId":"session1","sourceId":"live1","isConverted":true}',
    );

    await ctx.start();

    expect(ctx.server.to('/Sessions/Playing/Stopped').single.body, containsPair('LiveStreamId', 'tuner1'));
    expect(ctx.platform.store.read(_key), isNull);
    await ctx.finish();
  });

  testWidgets('nothing is kept of an open channel where another copy of the app may have it', (tester) async {
    final ctx = TestContext(tester, _tunesIn);
    ctx.platform.isAlone = false;
    await ctx.start();

    await ctx.play(newChannel(1));

    expect(ctx.server.to('/Sessions/Playing/Progress'), isNotEmpty);
    expect(ctx.platform.store.read(_key), isNull);
    await ctx.finish();
  });

  testWidgets('nothing is left of an open channel once its person has left this device', (tester) async {
    final ctx = TestContext(tester, _tunesIn);
    await ctx.start();
    await ctx.play(newChannel(1));
    expect(ctx.platform.store.read(_key), contains('tuner1'));
    // The server does not take it back.
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = 500;

    await ctx.session.signOut();
    await ctx.settle();

    expect(ctx.platform.store.read(_key), isNull);
    await ctx.finish();
  });
}
