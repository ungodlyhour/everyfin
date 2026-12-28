import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'cast_context.dart';
import 'harness.dart';

/// Somebody with a phone, whose film plays on a Chromecast.
Future<CastContext> _start(WidgetTester tester) async {
  final ctx = CastContext(tester);
  await ctx.begin(phone: const Size(400, 800));
  await ctx.cast();

  await ctx.play(newFilm(1));
  await ctx.settle(const Duration(seconds: 3));
  expect(ctx.playing, 'm1');
  return ctx;
}

/// Whose sign-ins the server was told to end, one after the other.
List<String?> _findEnded(CastContext ctx) => [
  for (final request in ctx.server.to('/Sessions/Logout'))
    RegExp('Token="([^"]*)"').firstMatch(request.headers['Authorization']!)?[1],
];

void main() {
  for (final (what, live, closing) in [
    ('closing the app gives back the FCast sign-in and the last place', false, true),
    ('signing out waits for the FCast channel even after leaving', true, false),
    ('signing out waits for the last FCast report even after leaving', false, false),
  ]) {
    testWidgets(what, (tester) async {
      final held = Completer<Object?>();
      final answer = {
        'PlaySessionId': 'p',
        'MediaSources': [
          {
            'Id': 'a',
            'Container': 'mp4',
            'SupportsDirectPlay': true,
            if (live) ...{'IsInfiniteStream': true, 'LiveStreamId': 'opened'},
          },
        ],
      };
      final ctx = CastContext(
        tester,
        answers: {
          if (!closing) 'POST /QuickConnect/Initiate': 401,
          'POST /Items/a/PlaybackInfo': live ? held : answer,
          'POST /LiveStreams/Close': 204,
          'POST /Sessions/Playing': 204,
          'POST /Sessions/Playing/Stopped': live || closing ? 204 : held,
        },
      );
      await ctx.begin(phone: const Size(400, 800));
      const receiver = (
        id: 'fcast:test',
        name: 'Screen',
        model: '',
        address: '192.0.2.4',
        port: 46899,
        hasPicture: true,
        playing: '',
        fcast: (fingerprint: null, version: null),
      );
      final devices = ctx.session.devices;
      devices.asker = (_) async => true;
      final choosing = devices.cast(receiver);
      await ctx.settle();
      expect((await choosing).isMade, true);
      final playing = devices.current.value!.play([
        BaseItemDto({
          'Id': 'a',
          'Type': live ? 'TvChannel' : 'Movie',
          'MediaType': 'Video',
          'MediaSources': answer['MediaSources'],
        }),
      ], start: 0);
      await ctx.settle();
      if (!live) {
        ctx.receiver.say(6, {'state': 1, 'time': 12});
        await ctx.settle();
      }
      expect(ctx.server.to('/Items/a/PlaybackInfo'), hasLength(1));
      if (closing) {
        final leaving = ctx.session.leave();
        await ctx.leave();
        await leaving;
        expect(_findEnded(ctx), ['cast-token']);
        expect(
          (ctx.server.to('/Sessions/Playing/Stopped').single.body as Map<String, Object?>)['PositionTicks'],
          120000000,
        );
      } else {
        unawaited(ctx.session.signOut());
        await ctx.leave();
        final early = _findEnded(ctx);
        held.complete(live ? answer : null);
        await ctx.leave();
        expect(early, isEmpty);
        expect(_findEnded(ctx), ['t1']);
      }
      await playing;
      expect(ctx.server.to(live ? '/LiveStreams/Close' : '/Sessions/Playing/Stopped'), hasLength(1));
      await ctx.finish();
    });
  }

  testWidgets('a film on a Chromecast ends with the sign-in, and before it', (tester) async {
    final ctx = await _start(tester);

    unawaited(ctx.session.signOut());
    await ctx.leave();

    expect(ctx.playing, isNull);
    expect(_findEnded(ctx), ['cast-token', 't1']);
    expect(ctx.platform.store.read('s1/u1/cast'), isNull);
    expect(ctx.device.lines, 0);
  });

  testWidgets('so does that of somebody who was here before', (tester) async {
    final ctx = await _start(tester);
    final accounts = ctx.services.accounts;
    await accounts.signIn(
      Account(serverId: 's1', serverName: 'Home', userId: 'u2', userName: 'Ann', token: 't2'),
      address: Uri.parse('http://server'),
    );
    await ctx.leave();
    expect((ctx.playing, ctx.device.lines), ('m1', 0));

    unawaited(ctx.services.signOut(accounts.find('s1/u1')!));
    await ctx.leave();

    expect(ctx.playing, isNull);
    expect(_findEnded(ctx), ['cast-token', 't1']);
    await ctx.finish();
  });

  testWidgets('a Chromecast that does not answer keeps nobody from leaving', (tester) async {
    final ctx = await _start(tester);
    ctx.device.isStuck = true;

    unawaited(ctx.session.signOut());
    await ctx.leave();

    expect(ctx.services.accounts.all.value, isEmpty);
    await ctx.finish();
  });

  testWidgets('a report about it names no address and no token', (tester) async {
    final ctx = await _start(tester);

    ctx.journal.add('cast-token at 192.168.1.7, server at 192.168.1.2');

    expect('${ctx.journal}', contains('… at server, server at server'));
    await ctx.finish();
  });
}
