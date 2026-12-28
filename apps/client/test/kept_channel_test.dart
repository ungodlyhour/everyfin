import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../../packages/core/test/memory_note.dart';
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

const _left = '{"liveStreamId":"tuner1","playSessionId":"session0","sourceId":"live1","isConverted":true}';

/// Somebody else comes to the TV, who may be on another server.
Future<void> _changePerson(TestContext ctx, {required String server}) async {
  await ctx.services.accounts.signIn(
    Account(serverId: server, serverName: 'Theirs', userId: 'u2', userName: 'Amy', token: 't2'),
    address: Uri.parse('http://$server'),
  );
  await ctx.settle();
  expect(ctx.session.account.userId, 'u2');
}

/// The reports that name the channel.
Iterable<Object?> _naming(TestContext ctx, String path) =>
    ctx.server.to(path).where((request) => (request.body! as Map<String, Object?>)['LiveStreamId'] == 'tuner1');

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
    final note = ctx.platform.sharedNote = MemoryNote();
    await ctx.start();

    await ctx.play(newChannel(1));

    expect(ctx.server.to('/Sessions/Playing/Progress'), isNotEmpty);
    expect(ctx.platform.store.read(_key), isNull);
    expect(note.text, isNotNull, reason: 'the others learn of it');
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

  for (final (server, isTold) in [('s1', false), ('s2', true)]) {
    // What was converted here would look the same to the server.
    testWidgets('a film that was converted on s1 ${isTold ? 'says nothing' : 'may be what is left'} of $server', (
      tester,
    ) async {
      final source = {
        ...(newFilm(1)['MediaSources']! as List<Object?>).single! as Map<String, Object?>,
        'SupportsDirectPlay': false,
        'TranscodingUrl': '/videos/m1/master.m3u8',
      };
      final ctx = TestContext(tester, {
        'POST /Items/m1/PlaybackInfo': {
          'PlaySessionId': 'session1',
          'MediaSources': [source],
        },
        'DELETE /Videos/ActiveEncodings': 204,
        'POST /Sessions/Playing/Stopped': 204,
        'GET /LiveTv/Timers': {'Items': <Object?>[]},
      });
      ctx.server.answers['GET /Sessions'] = (ApiRequest _) {
        final hasEnded = ctx.server
            .to('/Videos/ActiveEncodings')
            .any((request) => request.uri.queryParameters['playSessionId'] == 'session0');
        return [
          {
            'UserId': 'u2',
            'Client': 'test',
            'TranscodingInfo': {'Bitrate': 1000000, 'Framerate': ?hasEnded ? null : 25},
          },
        ];
      };
      await ctx.platform.store.write('$server/u2/open_channel', _left);
      await ctx.start();
      await ctx.play(newFilm(1));
      expect(ctx.platform.player.sessions.single.uri?.path, '/videos/m1/master.m3u8');

      await _changePerson(ctx, server: server);

      expect(_naming(ctx, '/Sessions/Playing/Stopped'), hasLength(isTold ? 1 : 0));
      await ctx.settle(leftConversionLimit);
      await ctx.finish();
    });
  }

  // Two servers with the same list of channels give them the same numbers.
  for (final (server, isKnown) in [('s1', false), ('s2', true)]) {
    testWidgets('a channel that s1 is still to take back is${isKnown ? '' : ' not'} known to be open on $server', (
      tester,
    ) async {
      final ctx = TestContext(tester, {..._tunesIn, 'GET /Sessions': <Object?>[]});
      await ctx.platform.store.write(_key, _left);
      await ctx.start();

      await _changePerson(ctx, server: server);
      await ctx.play(newChannel(1));

      expect(_naming(ctx, '/Sessions/Playing/Progress'), hasLength(isKnown ? 1 : 0));
      await ctx.settle(leftConversionLimit);
      await ctx.finish();
    });
  }
}
