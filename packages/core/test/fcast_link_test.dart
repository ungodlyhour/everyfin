import 'dart:async';

import 'package:cast/fcast.dart' show FCastLine;
import 'package:cast/src/flat.dart';
import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import '../../cast/test/pretended_fcast.dart';
import 'cast_context.dart';

const screen = (
  id: 'fcast:screen',
  name: 'Screen',
  model: '',
  address: '192.0.2.4',
  port: 46899,
  hasPicture: true,
  playing: '',
  fcast: (fingerprint: null, version: null),
);

const secure = (
  id: 'fcast:player',
  name: 'Player',
  model: '',
  address: '192.0.2.5',
  port: 46899,
  hasPicture: true,
  playing: '',
  fcast: (fingerprint: 'key', version: 4),
);

BaseItemDto film(String id) => BaseItemDto(newFilm(id));

void offer(CastContext ctx, String id, {String? file, bool live = false}) {
  ctx.server.answers.addAll({
    'POST /Items/$id/PlaybackInfo': {
      'PlaySessionId': 'run-$id',
      'MediaSources': [
        {
          ...((newFilm(id)['MediaSources']! as List).first as Json),
          if (live) ...{'LiveStreamId': 'channel', 'IsInfiniteStream': true},
          'SupportsDirectPlay': file != null,
          'Container': file ?? 'mkv',
          'TranscodingUrl': '/Videos/$id/master.m3u8?api_key=old&ApiKey=old&PlaySessionId=run-$id',
        },
      ],
    },
    'POST /Sessions/Playing': 204,
    'POST /Sessions/Playing/Progress': 204,
  });
}

Iterable<Object?> credentials(CastContext ctx) => [
  for (final page in ctx.pages)
    for (final command in page.asked) command['accessToken'],
  for (final page in ctx.ourPages) page.play['credentials'],
].whereType<String>();

void main() {
  for (final google in [false, true]) {
    check('a late Chromecast sign-in goes back to the server after changing people (Google $google)', (ctx) async {
      final held = Completer<Object?>();
      ctx.server.answers['POST /QuickConnect/Authorize'] = held;
      await ctx.cast();
      await ctx.play(['a']);
      expect(ctx.server.to('/QuickConnect/Authorize'), isNotEmpty);
      ctx.sut.stop();
      ctx.restart();
      ctx.sut.start();
      held.complete(true);
      await ctx.time.pass(second * 10);
      expect(credentials(ctx), isEmpty);
      expect(ctx.ended, ['cast-token-1']);
      expect(ctx.tokens, {'t1'});
    }, hasGoogle: google);

    for (final stop in [false, true]) {
      check(
        'a personal Chromecast cast can be ${stop ? 'stopped at sign-out' : 'rejoined'} after restart (Google $google)',
        (ctx) async {
          ctx.server.answers['POST /QuickConnect/Initiate'] = 401;
          await ctx.cast();
          await ctx.play(['a']);
          expect(credentials(ctx), contains('t1'));
          ctx.sut.stop();
          await ctx.time.pass(second);
          ctx.restart();
          if (stop) {
            unawaited(ctx.casts.signOut());
            await ctx.time.pass(second * 6);
            expect(ctx.device.page, isNull);
            expect(ctx.ended, isEmpty);
          } else {
            unawaited(ctx.sut.rejoinCast());
            await ctx.time.pass(second * 3);
            expect(ctx.sut.current.value?.item?.id, 'a');
          }
          expect(ctx.questions, isEmpty);
          expect(ctx.server.to('/QuickConnect/Initiate'), hasLength(1));
        },
        hasGoogle: google,
      );
    }

    check('the device limit lets a verified Chromecast play without a question (Google $google)', (ctx) async {
      ctx.server.answers['POST /QuickConnect/Authorize'] = 403;
      ctx.answer = false;
      await ctx.cast();
      await ctx.play(['a']);
      expect(ctx.questions, isEmpty);
      expect(credentials(ctx), contains('t1'));
    }, hasGoogle: google);

    check('a missing cast token cannot give a Chromecast the personal sign-in (Google $google)', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.sut.stop();
      await ctx.time.pass(second);
      await ctx.store.write('s1/u1/cast', null);
      ctx.restart();
      unawaited(ctx.sut.rejoinCast());
      await ctx.time.pass(second * 3);
      expect(ctx.sut.current.value, isNull);
      expect(credentials(ctx), isNot(contains('t1')));
    }, hasGoogle: google);

    check('switching off Chromecasts while FCast connects leaves no Chromecast to play on (Google $google)', (
      ctx,
    ) async {
      await ctx.cast();
      await ctx.play(['a']);
      ctx.receiver.answers = false;
      final arriving = ctx.choose(screen);
      await ctx.time.settle();
      expect(ctx.last?.device.id, screen.id);
      ctx.isOn.value = false;
      await ctx.time.settle();
      final selected = ctx.sut.current.value;
      ctx.receiver.hangUp();
      await ctx.time.pass(second * 10);
      expect(await arriving, false);
      expect(selected, isNull);
      expect(ctx.sut.current.value, isNull);
      expect(ctx.player.director, isNull);
      expect(ctx.last?.device.id, isNot(den.id));
    }, hasGoogle: google);
  }

  check('turning off Chromecasts still lets the chosen FCast receiver connect', (ctx) async {
    await ctx.cast();
    await ctx.play(['a']);
    ctx.receiver.answers = false;
    final arriving = ctx.choose(screen);
    await ctx.time.settle();
    ctx.isOn.value = false;
    await ctx.time.settle();
    expect(ctx.sut.current.value, isNull);
    expect(ctx.sut.needsThisApp, isTrue);
    ctx.receiver
      ..answers = true
      ..say(11, {'version': 3});
    await ctx.time.pass(second * 5);
    expect(await arriving, true);
    expect(ctx.remote.name, screen.name);
    expect(ctx.sut.needsThisApp, isTrue);
  });

  for (final retry in ['reopening', 'casting', 'signing out']) {
    check('a failed receiver logout is retried when $retry', (ctx) async {
      offer(ctx, 'a');
      await ctx.choose(screen, film('a'));
      const path = 'POST /Sessions/Logout';
      final reply = ctx.server.answers[path];
      ctx.server.answers[path] = 503;
      await ctx.remote.stop();
      await ctx.time.settle();
      expect(ctx.tokens, contains('cast-token-1'));
      ctx.server.answers[path] = reply;
      switch (retry) {
        case 'reopening':
          ctx.sut.stop();
          ctx.restart();
          ctx.sut.start();
        case 'casting':
          await ctx.remote.play([film('a')], start: 0);
        case 'signing out':
          await ctx.casts.signOut();
      }
      await ctx.time.settle();
      expect(ctx.ended, contains('cast-token-1'));
      expect(ctx.tokens, isNot(contains('cast-token-1')));
    });
  }

  check('stopping a stalled channel frees the same receiver at once and returns the channel later', (ctx) async {
    offer(ctx, 'live', live: true);
    offer(ctx, 'b');
    const key = 'POST /Items/live/PlaybackInfo';
    final reply = ctx.server.answers[key];
    final held = Completer<Object?>();
    ctx.server.answers[key] = held;
    ctx.server.answers['POST /LiveStreams/Close'] = 204;
    await ctx.choose(screen);
    final old = ctx.remote.play([BaseItemDto.of(id: 'live', type: BaseItemKind.tvChannel)], start: 0);
    await ctx.time.settle();
    await ctx.remote.stop();
    final next = ctx.remote.play([film('b')], start: 0);
    await ctx.time.settle();
    final sent = ctx.receiver.codes.contains(1);
    held.complete(reply);
    await ctx.time.pass(second * 5);
    expect(await old, isFalse);
    expect(await next, isTrue);
    expect(sent, isTrue);
    expect(ctx.remote.item?.id, 'b');
    expect(ctx.server.changes, containsAllInOrder(['POST /LiveStreams/Close', 'POST /Sessions/Logout']));
    expect(ctx.ended, ['cast-token-1']);
  });

  for (final next in [screen, den]) {
    check('an unwanted channel cannot delay a connection to ${next.name}', (ctx) async {
      offer(ctx, 'live', live: true);
      const key = 'POST /Items/live/PlaybackInfo';
      final reply = ctx.server.answers[key];
      final held = Completer<Object?>();
      ctx.server.answers[key] = held;
      ctx.server.answers['POST /LiveStreams/Close'] = 204;
      await ctx.choose(screen);
      final old = ctx.remote.play([BaseItemDto.of(id: 'live', type: BaseItemKind.tvChannel)], start: 0);
      await ctx.time.settle();
      ctx.sut.release();
      ctx.receiver = PretendedFCast();
      final choice = ctx.choose(next);
      await ctx.time.pass(second * 5);
      final selected = ctx.last?.step;
      final connected = ctx.sut.current.value;
      expect(ctx.ended, isEmpty);
      held.complete(reply);
      await ctx.time.pass(second * 5);
      expect(await old, false);
      expect(await choice, true);
      expect(selected, CastStep.ready);
      expect(connected, isNotNull);
      expect(ctx.server.changes, containsAllInOrder(['POST /LiveStreams/Close', 'POST /Sessions/Logout']));
    });
  }

  for (final version in [1, 2, 3, 4]) {
    for (final at in [1, 2300]) {
      check('version $version ignores the last word of A after Next at $at seconds until B starts', (ctx) async {
        ctx.receiver = PretendedFCast(version: version, fingerprint: version == 4 ? 'key' : null);
        for (final id in ['a', 'b', 'c']) {
          offer(ctx, id);
        }
        await ctx.cast(version == 4 ? secure : screen);
        await ctx.remote.play([film('a'), film('b'), film('c')], start: 0);

        void tick(int seconds) {
          if (version == 4) {
            ctx.receiver.flat(2, [second * seconds, minute * 40]);
          } else {
            ctx.receiver.say(6, {'state': 1, 'time': seconds});
          }
        }

        if (version == 4) ctx.receiver.flat(4, [2]);
        tick(at);
        await ctx.time.settle();
        await ctx.remote.next();
        if (version == 4 && at == 1) ctx.receiver.flat(4, [1]);
        tick(at + 1);
        if (version < 3) ctx.receiver.say(6, {'state': 2, 'time': 2400});
        if (version == 4) {
          if (at == 1) ctx.receiver.flat(4, [2]);
          ctx.receiver.flat(4, [4]);
        }
        await ctx.time.settle();
        expect(ctx.remote.item?.id, 'b');
        expect(ctx.remote.position, Duration.zero);
        expect(ctx.server.to('/Items/c/PlaybackInfo'), isEmpty);
        expect(ctx.server.to('/Sessions/Playing'), hasLength(1));

        if (version == 3) ctx.receiver.say(15, {'playData': ctx.receiver.words(1)});
        if (version == 4) ctx.receiver.flat(4, [1]);
        tick(0);
        if (version == 4) ctx.receiver.flat(4, [2]);
        tick(1);
        await ctx.time.settle();
        expect(ctx.remote.position, second);
        expect(ctx.server.to('/Sessions/Playing'), hasLength(2));
      });
    }
  }

  for (final version in [1, 2, 4]) {
    check('version $version starts the next film even if Playing comes before the clock moves', (ctx) async {
      ctx.receiver = PretendedFCast(version: version, fingerprint: version == 4 ? 'key' : null);
      offer(ctx, 'a');
      offer(ctx, 'b');
      await ctx.cast(version == 4 ? secure : screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      if (version == 4) {
        ctx.receiver
          ..flat(4, [2])
          ..flat(2, [minute, minute * 40]);
      } else {
        ctx.receiver.say(6, {'state': 1, 'time': 0.5});
      }
      await ctx.time.settle();
      await ctx.remote.next();
      if (version == 4) {
        ctx.receiver
          ..flat(4, [1])
          ..flat(4, [2]);
      } else {
        ctx.receiver.say(6, {'state': 1, 'time': 0.5});
      }
      await ctx.time.settle();
      expect(ctx.server.to('/Sessions/Playing'), hasLength(1));
      for (var n = 1; n <= 30; n++) {
        if (version == 4) {
          ctx.receiver.flat(2, [second * n, minute * 40]);
        } else {
          ctx.receiver.say(6, {'state': 1, 'time': n});
        }
        await ctx.time.pass(second);
      }
      expect(ctx.remote.item?.id, 'b');
      expect(ctx.remote.isWaiting, false);
      expect(ctx.server.to('/Sessions/Playing'), hasLength(2));
      expect(ctx.server.to('/Sessions/Playing/Progress'), isNotEmpty);
    });
  }

  check('a late Ended on version 4 separates the old Playing from the new clock', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(secure);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver
      ..flat(4, [2])
      ..flat(2, [minute, minute * 40]);
    await ctx.time.settle();
    await ctx.remote.next();
    ctx.receiver
      ..flat(4, [2])
      ..flat(4, [4])
      ..flat(2, [Duration.zero, minute * 40]);
    await ctx.time.settle();
    expect(ctx.server.to('/Sessions/Playing'), hasLength(1));
    ctx.receiver.flat(4, [2]);
    await ctx.time.settle();
    expect(ctx.server.to('/Sessions/Playing'), hasLength(2));
  });

  check('a failed load after Next cannot borrow a progress report from the earlier film', (ctx) async {
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver.say(6, {'state': 1, 'time': 2300});
    await ctx.time.settle();
    await ctx.remote.next();
    ctx.receiver
      ..say(6, {'state': 1, 'time': 2301})
      ..say(9, {'message': 'failed'});
    await ctx.time.settle();
    expect(ctx.server.to('/Sessions/Playing/Stopped').map((r) => (r.body as Json)['ItemId']), ['a']);
    expect(ctx.server.to('/Sessions/Playing'), hasLength(1));
  });

  for (final (how, insert) in [('Next', false), ('Next', true), ('a queue choice', true)]) {
    check('retry of $how keeps the title added ${insert ? 'before' : 'after'} the refused one', (ctx) async {
      offer(ctx, 'a');
      ctx.server.answers['POST /Items/b/PlaybackInfo'] = {'MediaSources': []};
      await ctx.choose(screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      ctx.receiver.say(6, {'state': 1, 'time': 12});
      await ctx.time.settle();
      final id = ctx.remote.session.value.nowPlayingQueue.last.playlistItemId;
      if (how == 'Next') {
        await ctx.remote.next();
      } else {
        await ctx.remote.jumpTo(1);
      }
      await ctx.remote.add([film('c')], isNext: insert);
      offer(ctx, 'b');
      final starts = ctx.starts;
      await ctx.sut.tryAgain();
      await ctx.time.settle();
      expect(ctx.starts, starts + 1);
      expect(ctx.remote.item?.id, 'b');
      expect(ctx.remote.queue.value.items.map((item) => item.id), insert ? ['a', 'c', 'b'] : ['a', 'b', 'c']);
      expect(ctx.remote.session.value.playlistItemId, id);
      expect(ctx.sut.canTryAgain, false);
    });
  }

  for (final move in [false, true]) {
    check('retry of a refused ${move ? 'Next' : 'replacement'} survives the end of the film before', (ctx) async {
      offer(ctx, 'a');
      ctx.server.answers['POST /Items/b/PlaybackInfo'] = {'MediaSources': []};
      await ctx.choose(screen);
      await ctx.remote.play([film('a'), if (move) film('b')], start: 0);
      ctx.receiver.say(6, {'state': 1, 'time': 2399});
      await ctx.time.settle();
      if (move) {
        await ctx.remote.next();
      } else {
        await ctx.remote.play(
          [film('b')],
          start: 0,
          from: minute,
          tracks: const TrackChoice(audioIndex: 2, subtitleIndex: 3),
        );
      }
      final old = ctx.receiver.words(1);
      offer(ctx, 'b');
      ctx.receiver
        ..say(6, {'state': 0})
        ..say(19, {
          'event': {'type': 1, 'item': old},
        });
      await ctx.time.settle();
      expect(ctx.remote.item, isNull);
      expect(ctx.sut.canTryAgain, true);
      expect(ctx.ended, ['cast-token-1']);
      await ctx.sut.tryAgain();
      expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
      expect(ctx.receiver.words(1)['time'] ?? 0, move ? 0 : 60);
      if (!move) {
        final body = ctx.server.to('/Items/b/PlaybackInfo').last.body as Json;
        expect((body['AudioStreamIndex'], body['SubtitleStreamIndex']), (2, 3));
      }
    });
  }

  check('retry stays available when the first picture of A comes after the refusal of B', (ctx) async {
    offer(ctx, 'a');
    ctx.server.answers['POST /Items/b/PlaybackInfo'] = {'MediaSources': []};
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    await ctx.remote.next();
    expect(ctx.sut.canTryAgain, true);
    ctx.receiver.say(6, {'state': 1, 'time': 2});
    await ctx.time.settle();
    expect(ctx.sut.canTryAgain, true);
    expect(ctx.remote.item?.id, 'a');
  });

  for (final manual in [true, false]) {
    check('retry remembers a refused ${manual ? 'Next' : 'replacement'} while A keeps playing', (ctx) async {
      offer(ctx, 'a');
      ctx.server.answers['POST /Items/b/PlaybackInfo'] = {'MediaSources': []};
      await ctx.choose(screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      ctx.receiver.say(6, {'state': 1, 'time': 13});
      await ctx.time.settle();
      if (manual) {
        await ctx.remote.next();
      } else {
        await ctx.remote.play([film('b')], start: 0, from: minute);
      }
      expect(ctx.remote.item?.id, 'a');
      expect(ctx.remote.position, second * 13);
      expect(ctx.sut.canTryAgain, true);
      expect(ctx.server.to('/Sessions/Playing/Stopped'), isEmpty);
      offer(ctx, 'b');
      await ctx.sut.tryAgain();
      expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
      expect(ctx.receiver.words(1)['time'] ?? 0, manual ? 0 : 60);
    });
  }

  for (final google in [false, true]) {
    check('declining a switch leaves the Chromecast playing and chosen (Google $google)', (ctx) async {
      await ctx.cast();
      await ctx.play(['a']);
      final previous = ctx.remote;
      final saved = {...ctx.store.values};
      expect(saved.keys.any((k) => k.endsWith('/castDevice')), true);
      ctx.answer = false;
      expect(await ctx.choose(screen, film('b')), false);
      expect(ctx.missed, isNull);
      expect(ctx.tokens, contains('cast-token-1'));
      expect(ctx.store.values, saved);
      expect(ctx.sut.current.value, same(previous));
      expect(ctx.last?.device.id, den.id);
    }, hasGoogle: google);
  }

  check('choosing the receiver again during consent leaves both films on hold', (ctx) async {
    await ctx.cast();
    await ctx.play(['a']);
    final previous = ctx.remote;
    final answer = Completer<bool>();
    ctx.answer = answer;
    var sent = false;
    final first = ctx.choose(screen, film('b'));
    await ctx.time.settle();
    expect(ctx.questions.last, isA<DoubtQuestion>());
    final next = ctx.sut.cast(
      screen,
      instead: Instead(film('c'), () async {
        sent = true;
      }),
    );
    await ctx.time.settle();
    answer.complete(false);
    expect(await first, false);
    expect(sent, false);
    expect((await next).isMade, false);
    expect(ctx.remote, same(previous));
    expect(ctx.remote.item?.id, 'a');
  });

  check('returning to the same person while the last report is held keeps both sign-ins apart', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 8});
    await ctx.time.settle();
    final report = Completer<Object?>();
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = report;
    ctx.sut.stop();
    await ctx.time.settle();
    ctx.restart();
    ctx.sut.start();
    ctx.receiver = PretendedFCast();
    await ctx.choose(screen, film('a'));
    final before = {...ctx.tokens};
    report.complete(null);
    await ctx.time.settle();
    expect(before, containsAll(['cast-token-1', 'cast-token-2']));
    expect(ctx.ended, ['cast-token-1']);
    expect(ctx.store.values.values.join(), contains('cast-token-2'));
    await ctx.remote.stop();
    expect(ctx.ended, ['cast-token-1', 'cast-token-2']);
  });

  for (final stopped in [false, true]) {
    check('a menu choice cancelled by ${stopped ? 'stop' : 'another sender'} cannot start after its list arrives', (
      ctx,
    ) async {
      offer(ctx, 'a');
      final held = Completer<void>();
      final choice = ctx.sut.cast(
        screen,
        instead: Instead(film('a'), () async {
          await held.future;
          await ctx.player.play(film('a'));
        }),
      );
      await ctx.time.settle();
      expect(ctx.questions, hasLength(1));
      if (stopped) {
        ctx.receiver.say(6, {'state': 0});
      } else {
        ctx.receiver.say(15, {
          'playData': {'url': 'theirs'},
        });
      }
      await ctx.time.settle();
      held.complete();
      await choice;
      await ctx.time.settle();
      expect(ctx.receiver.codes, isNot(contains(1)));
      expect(ctx.ended, ['cast-token-1']);
      expect(ctx.questions, hasLength(1));
      if (!stopped) {
        ctx.answer = false;
        expect(await ctx.remote.play([film('a')], start: 0), false);
        expect(ctx.questions.last, isA<InsteadQuestion>());
      }
    });
  }

  check('a list arriving after the receiver is lost cannot start on this device', (ctx) async {
    final held = Completer<void>();
    final item = BaseItemDto(ctx.server.answers['GET /Items/e1']! as Json);
    final choice = ctx.sut.cast(
      screen,
      instead: Instead(item, () async {
        // The same request as when fetching an album or playlist.
        final asked = ctx.player.ask();
        await held.future;
        if (asked == ctx.player.asked.value) await ctx.player.playAll([item]);
      }),
    );
    await ctx.time.settle();
    expect(ctx.sut.current.value, isNotNull);
    ctx.receiver.hangUp();
    await ctx.time.settle();
    expect(ctx.sut.current.value, isNull);
    held.complete();
    final result = await choice;
    await ctx.time.settle();
    expect(ctx.player.isIdle, true);
    expect(result.isMade, false);
    expect(ctx.ended, ['cast-token-1']);
  });

  for (final occupied in [false, true]) {
    check('adding during the first load keeps both films with one decision (occupied $occupied)', (ctx) async {
      if (occupied) ctx.receiver = PretendedFCast(playing: {'url': 'other'});
      offer(ctx, 'a');
      offer(ctx, 'b');
      await ctx.choose(screen);
      const key = 'POST /Items/a/PlaybackInfo';
      final answer = ctx.server.answers[key];
      final hold = Completer<Object?>();
      ctx.server.answers[key] = hold;
      final play = ctx.remote.play([film('a')], start: 0);
      await ctx.time.settle();
      ctx.answer = false;
      await ctx.remote.add([film('b')], isNext: true);
      hold.complete(answer);
      expect(await play, true);
      expect(ctx.remote.queue.value.items.map((i) => i.id), ['a', 'b']);
      ctx.receiver.say(6, {'state': 1, 'time': 1});
      await ctx.time.settle();
      expect(ctx.remote.item?.id, 'a');
      expect(ctx.remote.queue.value.items.map((i) => i.id), ['a', 'b']);
      expect(ctx.questions.whereType<InsteadQuestion>(), hasLength(occupied ? 1 : 0));
    });
  }

  for (final device in [den, kitchen]) {
    check('late sign-out cannot erase the Chromecast in the ${device.name} after returning', (ctx) async {
      await ctx.cast();
      await ctx.play(['b']);
      offer(ctx, 'a');
      await ctx.choose(screen, film('a'));
      ctx.receiver.say(6, {'state': 1, 'time': 10});
      await ctx.time.settle();
      final report = Completer<Object?>();
      ctx.server.answers['POST /Sessions/Playing/Stopped'] = report;
      final leaving = ctx.casts.signOut();
      await ctx.time.settle();
      ctx.sut.stop();
      ctx.restart();
      ctx.sut.start();
      await ctx.cast(device);
      await ctx.play(['b']);
      final saved = ctx.store.values.entries.singleWhere((e) => e.key.endsWith('/castDevice'));
      report.complete(null);
      await ctx.time.pass(second * 10);
      await leaving;
      expect(ctx.store.values[saved.key], saved.value);
      // Rejoining the same page keeps its sign-in. A different device gets a new one.
      final token = device == den ? 'cast-token-1' : 'cast-token-3';
      expect(ctx.store.values.values, contains(token));
      expect(ctx.tokens, contains(token));
      expect(ctx.ended, isNot(contains(token)));
      expect(ctx.remote.item?.id, 'b');
    });
  }

  check('after declining to replace another film a new choice still connects', (ctx) async {
    ctx.receiver = PretendedFCast(playing: {'url': 'other'});
    ctx.answer = false;
    expect(await ctx.choose(screen, film('a')), false);
    expect(ctx.last, isNull);
    ctx.answer = true;
    ctx.receiver = PretendedFCast();
    expect(await ctx.choose(screen), true);
    expect(ctx.sut.current.value, isNotNull);
  });

  check('a choice that finds no songs leaves the screen ready without a sign-in', (ctx) async {
    await ctx.sut.cast(screen, instead: Instead(film('a'), () async {}));
    await ctx.time.settle();
    expect(ctx.tokens, {'t1'});
    expect(ctx.last?.step, CastStep.ready);
    expect(ctx.receiver.codes, [11, 14, 17]);
  });

  for (final event in ['lost', 'taken', 'stopped']) {
    check('a screen $event while the local player closes never becomes current', (ctx) async {
      await ctx.player.play(BaseItemDto(ctx.server.answers['GET /Items/e1']! as Json));
      await ctx.time.settle();
      final held = ctx.playing.player.current.holdClose = Completer<void>();
      offer(ctx, 'e1');
      final choosing = ctx.choose(screen);
      await ctx.time.settle();
      expect(ctx.receiver.codes, contains(1));
      switch (event) {
        case 'lost':
          ctx.receiver.hangUp();
        case 'taken':
          ctx.receiver.say(15, {
            'playData': {'url': 'another'},
          });
        case 'stopped':
          ctx.receiver.say(6, {'state': 0});
      }
      await ctx.time.settle();
      held.complete();
      expect(await choosing, false);
      expect(ctx.sut.current.value, isNull);
      expect(ctx.player.director, isNull);
      await ctx.time.settle();
      expect(ctx.ended, ['cast-token-1']);
      ctx.receiver = PretendedFCast();
      expect(await ctx.choose(screen), true);
      expect(ctx.sut.current.value, isNotNull);
    });
  }

  check('a stop while the next episode is opening cancels the advance', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(secure);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    const key = 'POST /Items/b/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final pending = Completer<Object?>();
    ctx.server.answers[key] = pending;
    ctx.receiver
      ..flat(4, [2])
      ..flat(4, [4]);
    await ctx.time.settle();
    expect(ctx.server.to('/Items/b/PlaybackInfo'), hasLength(1));
    ctx.receiver.flat(8, []);
    await ctx.time.settle();
    pending.complete(answer);
    await ctx.time.settle();
    expect(ctx.receiver.codes, [11, 20, 20]);
    expect(ctx.ended, ['cast-token-1']);
    expect(ctx.remote.item, isNull);
  });

  for (final version in [1, 2]) {
    check('a version $version receiver occupied during preparation needs a fresh decision', (ctx) async {
      ctx.receiver = PretendedFCast(version: version);
      await ctx.cast(screen);
      offer(ctx, 'a');
      const key = 'POST /Items/a/PlaybackInfo';
      final answer = ctx.server.answers[key];
      final pending = Completer<Object?>();
      ctx.server.answers[key] = pending;
      final play = ctx.remote.play([film('a')], start: 0);
      await ctx.time.settle();
      ctx.receiver.say(6, {'state': version, 'time': 80});
      await ctx.time.settle();
      pending.complete(answer);
      expect(await play, false);
      await ctx.time.settle();
      expect(ctx.receiver.codes, isNot(contains(1)));
      expect(ctx.ended, ['cast-token-1']);
      ctx.answer = false;
      expect(await ctx.remote.play([film('a')], start: 0), false);
      expect(ctx.questions.last, isA<InsteadQuestion>());
    });
  }

  for (final stop in [false, true]) {
    check('a late answer to the replacement question is ignored after ${stop ? 'a stop' : 'another film'}', (
      ctx,
    ) async {
      ctx.receiver = PretendedFCast(playing: {'url': 'other'});
      offer(ctx, 'a');
      await ctx.choose(screen);
      final answer = Completer<bool>();
      ctx.answer = answer;
      final play = ctx.remote.play([film('a')], start: 0);
      await ctx.time.settle();
      expect(ctx.questions.single, isA<InsteadQuestion>());
      if (stop) {
        ctx.receiver.say(6, {'state': 0});
      } else {
        ctx.receiver.say(15, {
          'playData': {'url': 'third'},
        });
      }
      await ctx.time.settle();
      answer.complete(true);
      expect(await play, false);
      expect(ctx.server.to('/QuickConnect/Initiate'), isEmpty);
      expect(ctx.receiver.codes, isNot(contains(1)));
    });
  }

  check('cancelling our replacement leaves the original film with its sender', (ctx) async {
    ctx.receiver = PretendedFCast(playing: {'url': 'other'});
    await ctx.choose(screen);
    offer(ctx, 'a');
    const key = 'POST /Items/a/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final hold = Completer<Object?>();
    ctx.server.answers[key] = hold;
    final play = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    await ctx.remote.stop();
    hold.complete(answer);
    expect(await play, false);
    await ctx.time.settle();
    expect(ctx.ended, ['cast-token-1']);
    expect(ctx.receiver.codes, isNot(contains(4)));
    ctx.answer = false;
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect(ctx.questions.last, isA<InsteadQuestion>());
  });

  check('another film right after idle never lends its place to ours', (ctx) async {
    ctx.receiver = PretendedFCast(version: 2);
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver
      ..say(6, {'state': 1, 'time': 7})
      ..say(6, {'state': 0})
      ..say(6, {'state': 1, 'time': 128});
    await ctx.time.pass(second * 12);
    expect(ctx.server.to('/Sessions/Playing/Progress'), isEmpty);
    expect((ctx.server.to('/Sessions/Playing/Stopped').single.body as Json)['PositionTicks'], (second * 7).inTicks);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('idle cancels a replacement even when the answer comes straight away', (ctx) async {
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 17});
    await ctx.time.settle();
    const key = 'POST /Items/b/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final pending = Completer<Object?>();
    ctx.server.answers[key] = pending;
    final play = ctx.remote.play([film('b')], start: 0);
    await ctx.time.settle();
    ctx.receiver.say(6, {'state': 0});
    await ctx.time.settle();
    pending.complete(answer);
    expect(await play, false);
    await ctx.time.pass(second);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('the end naming our film half a second after idle starts the next one', (ctx) async {
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver
      ..say(6, {'state': 1, 'time': 2399})
      ..say(6, {'state': 0});
    await ctx.time.pass(const Duration(milliseconds: 500));
    ctx.receiver.say(19, {
      'event': {'type': 1, 'item': ctx.receiver.words(1)},
    });
    await ctx.time.settle();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
    expect(ctx.ended, isEmpty);
  });

  check('a different item selected from the receiver queue ends our reports', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a');
    await ctx.choose(secure, film('a'));
    ctx.receiver
      ..flat(4, [2])
      ..flat(2, [second * 7, minute * 40])
      ..flat(11, [
        Flat([
          Flat(['video/mp4', 'other']),
        ]),
        3,
        Flat([]),
      ])
      ..flat(15, [
        1,
        Flat([1]),
      ])
      ..flat(2, [second * 120, minute * 2]);
    await ctx.time.pass(second * 11);
    expect(ctx.sut.current.value, isNull);
    expect(ctx.server.to('/Sessions/Playing/Progress'), isEmpty);
    expect((ctx.server.to('/Sessions/Playing/Stopped').single.body as Json)['PositionTicks'], (second * 7).inTicks);
    expect(ctx.ended, ['cast-token-1']);
  });

  for (final minutes in [30, 50]) {
    check('a version 1 pause uses the selected $minutes minute file', (ctx) async {
      ctx.receiver = PretendedFCast(version: 1);
      offer(ctx, 'a');
      offer(ctx, 'b');
      final data = ctx.server.answers['POST /Items/a/PlaybackInfo']! as Json;
      ((data['MediaSources']! as List).first as Json)['RunTimeTicks'] = (minute * minutes).inTicks;
      await ctx.cast(screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      expect(ctx.remote.duration, minute * minutes);
      ctx.receiver.say(6, {'state': 1, 'time': 2});
      await ctx.time.settle();
      expect(ctx.remote.duration, minute * minutes);
      if (minutes > 40) {
        ctx.receiver.say(6, {'state': 2, 'time': 2460});
        await ctx.time.settle();
        expect(ctx.remote.item?.id, 'a');
      }
      ctx.receiver.say(6, {'state': 2, 'time': minutes * 60});
      await ctx.time.settle();
      expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
    });
  }

  for (final change in [false, true]) {
    check('a song added while ${change ? 'changing sound' : 'moving on'} stays in the queue', (ctx) async {
      for (final id in ['a', 'b', 'c']) {
        offer(ctx, id);
      }
      await ctx.choose(screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      ctx.receiver.say(6, {'state': 1, 'time': 2});
      await ctx.time.settle();
      final key = 'POST /Items/${change ? 'a' : 'b'}/PlaybackInfo';
      final answer = ctx.server.answers[key];
      final pending = Completer<Object?>();
      ctx.server.answers[key] = pending;
      final move = change ? ctx.remote.selectAudio(2) : ctx.remote.next();
      await ctx.time.settle();
      await ctx.remote.add([film('c')], isNext: false);
      pending.complete(answer);
      await move;
      ctx.receiver.say(6, {'state': 1, 'time': 2});
      await ctx.time.settle();
      expect(ctx.remote.queue.value.items.map((item) => item.id), ['a', 'b', 'c']);
      expect(ctx.remote.item?.id, change ? 'a' : 'b');
    });
  }

  check('a separate sign-in over two secure connections needs no question', (ctx) async {
    ctx.restart(address: 'https://server');
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(secure, film('a'));
    expect(ctx.questions, isEmpty);
    expect(ctx.receiver.codes, [11, 20, 20]);
  });

  check('a secure receiver still warns about a server reached over HTTP', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(secure, film('a'));
    final question = ctx.questions.single as DoubtQuestion;
    expect(question.isServerSecure, false);
    expect(question.isPersonal, false);
  });

  check('even on HTTPS a personal sign-in needs consent for the chosen receiver', (ctx) async {
    ctx.restart(address: 'https://server');
    ctx.server.answers['POST /QuickConnect/Initiate'] = const RequestRejected(401, '/QuickConnect');
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(secure, film('a'));
    final question = ctx.questions.single as DoubtQuestion;
    expect(question.isServerSecure, true);
    expect(question.isPersonal, true);
    await ctx.remote.stop();
    await ctx.remote.play([film('a')], start: 0);
    expect(ctx.remote.item?.id, 'a');
    expect(ctx.questions, hasLength(1));
    ctx.sut.release();
    await ctx.time.settle();
    ctx.receiver = PretendedFCast();
    await ctx.choose(screen, film('a'));
    expect(ctx.questions, hasLength(2));
  });

  check('the question waits for the sign-in and declining hands nothing to any sender', (ctx) async {
    ctx.server.answers['POST /QuickConnect/Initiate'] = const RequestRejected(401, '/QuickConnect');
    offer(ctx, 'a');
    await ctx.choose(screen);
    expect(ctx.questions, isEmpty);
    ctx.answer = false;
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect(ctx.questions, hasLength(1));
    expect(ctx.server.to('/QuickConnect/Initiate'), hasLength(1));
    expect(ctx.receiver.codes, [11, 14, 17]);
    expect(ctx.last?.step, CastStep.ready);
    expect(ctx.sut.canTryAgain, false);
  });

  check('a second sender can see only a casting sign-in and it ends after the last report', (ctx) async {
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(screen, film('a'));
    final relayed = ctx.receiver.words(1);
    final other = PretendedFCast(playing: relayed);
    final secondLine = await FCastLine.open(other);
    expect(secondLine.media?.url, isNot(contains('t1')));
    expect((relayed['headers'] as Json)['Authorization'], isNot(contains('"t1"')));
    secondLine.cut();
    ctx.receiver.say(6, {'state': 1, 'time': 20});
    await ctx.time.settle();
    final held = Completer<Object?>();
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = held;
    final stop = ctx.remote.stop();
    await ctx.time.settle();
    expect(ctx.ended, isEmpty);
    held.complete(null);
    await stop;
    await ctx.time.settle();
    expect(ctx.ended, ['cast-token-1']);
    await ctx.remote.play([film('a')], start: 0);
    expect((ctx.receiver.words(1)['headers'] as Json)['Authorization'], contains('cast-token-2'));
    expect(ctx.questions, hasLength(1));
  });

  check('the last channel is returned before sign-out even if tuning finishes late', (ctx) async {
    offer(ctx, 'live', live: true);
    const key = 'POST /Items/live/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final pending = Completer<Object?>();
    ctx.server.answers[key] = pending;
    ctx.server.answers['POST /LiveStreams/Close'] = 204;
    await ctx.choose(screen);
    final start = ctx.remote.play([BaseItemDto.of(id: 'live', type: BaseItemKind.tvChannel)], start: 0);
    await ctx.time.settle();
    expect(ctx.server.to('/Items/live/PlaybackInfo'), hasLength(1));
    final leaving = ctx.casts.signOut();
    await ctx.time.settle();
    expect(ctx.ended, isEmpty);
    pending.complete(answer);
    expect(await start, false);
    await leaving;
    expect(ctx.server.changes, containsAllInOrder(['POST /LiveStreams/Close', 'POST /Sessions/Logout']));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a stalled final report cannot keep the person waiting at sign-out', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 12});
    await ctx.time.settle();
    final report = Completer<Object?>();
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = report;
    var left = false;
    final leaving = ctx.casts.signOut().then((_) => left = true);
    await ctx.time.pass(second * 4);
    final inTime = left;
    expect(ctx.ended, isEmpty);
    report.complete(null);
    await leaving;
    await ctx.time.settle();
    expect(inTime, true);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a film cancelled during the last report never gets a fresh sign-in', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 1});
    await ctx.time.settle();
    final held = Completer<Object?>();
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = held;
    final stop = ctx.remote.stop();
    await ctx.time.settle();
    final start = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    final cancel = ctx.remote.stop();
    await ctx.time.settle();
    held.complete(null);
    await stop;
    await cancel;
    expect(await start, false);
    expect(ctx.server.to('/QuickConnect/Initiate'), hasLength(1));
  });

  check('taking the screen while the question is open ends the unused sign-in immediately', (ctx) async {
    final answer = Completer<bool>();
    ctx.answer = answer;
    await ctx.choose(screen);
    final playing = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    expect(ctx.questions, hasLength(1));
    ctx.receiver.say(15, {
      'playData': {'url': 'other'},
    });
    await ctx.time.settle();
    final ended = ctx.ended.toList();
    answer.complete(true);
    expect(await playing, false);
    expect(ended, ['cast-token-1']);
    expect(ctx.receiver.codes, isNot(contains(1)));
  });

  check('a stop on the receiver before the first picture ends the sign-in', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a');
    await ctx.choose(secure, film('a'));
    ctx.receiver.flat(8, []);
    await ctx.time.settle();
    expect(ctx.last!.step, CastStep.ready);
    expect(ctx.remote.item, isNull);
    expect(ctx.ended, ['cast-token-1']);
    expect(ctx.server.to('/Sessions/Playing/Stopped'), isEmpty);
  });

  check('the old receiver keeps its sign-in until a slow final report reaches the server', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 12});
    await ctx.time.settle();
    final report = Completer<Object?>();
    ctx.server.answers['POST /Sessions/Playing/Stopped'] = report;
    ctx.sut.release();
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    final next = ctx.choose(secure, film('a'));
    await ctx.time.pass(second * 10);
    final attempts = ctx.server.to('/QuickConnect/Initiate').length;
    expect(ctx.ended, isEmpty);
    report.complete(null);
    await next;
    await ctx.time.settle();
    expect(attempts, 2);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a lost answer to Quick Connect leaves no sign-in or secret in the log', (ctx) async {
    const key = 'POST /Users/AuthenticateWithQuickConnect';
    final answer = ctx.server.answers[key];
    ctx.server.answers[key] = () {
      ctx.server.answers[key] = answer;
      throw const ServerUnreachable('lost answer for cast-token-1');
    };
    expect(await ctx.choose(screen, film('a')), false);
    await ctx.time.settle();
    expect(ctx.receiver.codes, isNot(contains(1)));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a silent player is lost and the server stops getting progress', (ctx) async {
    ctx.receiver = PretendedFCast(version: 1);
    offer(ctx, 'a');
    await ctx.cast(screen);
    await ctx.remote.play([film('a')], start: 0);
    ctx.receiver.say(6, {'state': 1, 'time': 5});
    await ctx.time.pass(minute * 3);
    expect(ctx.sut.current.value, isNull);
    expect(ctx.server.to('/Sessions/Playing/Progress').length, lessThan(3));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('another sender during handover leaves the film playing here', (ctx) async {
    await ctx.player.play(film('a'));
    await ctx.time.settle();
    offer(ctx, 'a');
    final answer = ctx.server.answers['POST /Items/a/PlaybackInfo'];
    final pending = Completer<Object?>();
    ctx.server.answers['POST /Items/a/PlaybackInfo'] = pending;
    final chosen = ctx.choose(screen);
    await ctx.time.settle();
    expect(ctx.server.to('/Items/a/PlaybackInfo'), isNotEmpty);
    ctx.receiver.say(15, {
      'playData': {'url': 'other'},
    });
    await ctx.time.settle();
    pending.complete(answer);
    expect(await chosen, false);
    expect(ctx.player.isIdle, false);
    expect(ctx.receiver.codes, [11, 14, 17]);
    await ctx.time.settle();
    expect(ctx.ended, ['cast-token-1']);
  });

  for (final version in [1, 2]) {
    check('version $version goes on only when paused at the very end', (ctx) async {
      ctx.receiver = PretendedFCast(version: version);
      offer(ctx, 'a');
      offer(ctx, 'b');
      await ctx.cast(screen);
      await ctx.remote.play([film('a'), film('b')], start: 0);
      ctx.receiver.say(6, {'state': 1, 'time': 2398});
      ctx.receiver.say(6, {'state': 2, 'time': 2399});
      await ctx.time.settle();
      expect(ctx.remote.item!.id, 'a');
      ctx.receiver.say(6, {'state': 2, 'time': 2400, if (version == 2) 'duration': 2400});
      await ctx.time.settle();
      expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
      expect(ctx.server.to('/Sessions/Playing/Stopped'), hasLength(1));
    });
  }

  check('stop on the receiver in the last second starts nothing', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4, fingerprint: 'key');
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(secure);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver
      ..flat(4, [2])
      ..flat(2, [second * 2399, minute * 40])
      ..flat(8, []);
    await ctx.time.settle();
    expect(ctx.server.to('/Items/b/PlaybackInfo'), isEmpty);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a late end of the first film leaves the second one alone', (ctx) async {
    for (final id in ['a', 'b', 'c']) {
      offer(ctx, id);
    }
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b'), film('c')], start: 0);
    final old = ctx.receiver.words(1);
    await ctx.remote.next();
    ctx.receiver.say(15, {'playData': ctx.receiver.words(1)});
    ctx.receiver.say(6, {'state': 1, 'time': 1});
    ctx.receiver.say(19, {
      'event': {'type': 1, 'item': old},
    });
    await ctx.time.settle();
    expect(ctx.server.to('/Sessions/Playing'), hasLength(1));
    expect(ctx.server.to('/Sessions/Playing/Stopped'), isEmpty);
    expect(ctx.server.to('/Items/c/PlaybackInfo'), isEmpty);
    expect(ctx.remote.item!.id, 'b');
  });

  for (final minutes in [30, 50]) {
    check('a $minutes minute version counts as watched at its end', (ctx) async {
      offer(ctx, 'a');
      await ctx.choose(screen, film('a'));
      ctx.receiver.say(6, {'state': 1, 'time': minutes * 60, 'duration': minutes * 60});
      ctx.receiver.say(19, {
        'event': {'type': 1, 'item': ctx.receiver.words(1)},
      });
      await ctx.time.settle();
      final stop = ctx.server.to('/Sessions/Playing/Stopped').single.body as Json;
      expect(stop['PositionTicks'], (minute * (minutes < 40 ? 40 : minutes)).inTicks);
      expect(ctx.ended, ['cast-token-1']);
    });
  }

  check('a stop from the screen while a new film loads cannot send a revoked sign-in', (ctx) async {
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(6, {'state': 1, 'time': 4});
    await ctx.time.settle();
    const key = 'POST /Items/b/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final pending = Completer<Object?>();
    ctx.server.answers[key] = pending;
    final next = ctx.remote.play([film('b')], start: 0);
    await ctx.time.settle();
    ctx.receiver.say(6, {'state': 0});
    await ctx.time.pass(second);
    pending.complete(answer);
    expect(await next, false);
    await ctx.time.settle();
    expect(ctx.ended, ['cast-token-1']);
    expect(ctx.receiver.codes.where((code) => code == 1), hasLength(1));
  });

  check('an old end during manual Next cannot skip the chosen film or start it twice', (ctx) async {
    offer(ctx, 'a');
    offer(ctx, 'b');
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver.say(6, {'state': 1, 'time': 5});
    await ctx.time.settle();
    const key = 'POST /Items/b/PlaybackInfo';
    final answer = ctx.server.answers[key];
    final pending = Completer<Object?>();
    ctx.server.answers[key] = pending;
    final next = ctx.remote.next();
    await ctx.time.settle();
    ctx.receiver.say(19, {
      'event': {'type': 1, 'item': ctx.receiver.words(1)},
    });
    await ctx.time.settle();
    pending.complete(answer);
    await next;
    await ctx.time.settle();
    expect(ctx.server.to('/Items/b/PlaybackInfo'), hasLength(1));
    expect(ctx.remote.item?.id, 'b');
  });

  check('if the next film is refused retry begins with that film', (ctx) async {
    offer(ctx, 'a');
    ctx.server.answers['POST /Items/b/PlaybackInfo'] = {'MediaSources': []};
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    ctx.receiver.say(6, {'state': 1, 'time': 8});
    ctx.receiver.say(19, {
      'event': {'type': 1, 'item': ctx.receiver.words(1)},
    });
    await ctx.time.settle();
    expect(ctx.remote.item, isNull);
    await ctx.time.pass(minute);
    expect(ctx.last!.trouble, CastTrouble.refused);
    expect(ctx.sut.canTryAgain, true);
    offer(ctx, 'b');
    await ctx.sut.tryAgain();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
  });

  check('idle just before an Android playback error offers to continue here', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver
      ..say(6, {'state': 1, 'time': 32})
      ..say(6, {'state': 0, 'time': 0})
      ..say(9, {'message': 'failed'});
    await ctx.time.pass(second * 10);
    expect(ctx.last!.trouble, CastTrouble.stopped);
    expect(ctx.sut.canTakeBack, true);
    expect(ctx.remote.place!.position, second * 32);
  });

  check('without Quick Connect the sign-in stays in the header when the receiver takes one', (ctx) async {
    ctx.server.answers['POST /QuickConnect/Initiate'] = const RequestRejected(401, '/QuickConnect');
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(screen, film('a'));
    final play = ctx.receiver.words(1);
    expect(play['url'], isNot(contains('t1')));
    expect((play['headers'] as Json)['Authorization'], contains('Token="t1"'));
    await ctx.sut.letGo();
    expect(ctx.ended, isEmpty);
  });

  check('a receiver with no headers gets the casting sign-in in the address', (ctx) async {
    ctx.receiver = PretendedFCast(version: 1);
    offer(ctx, 'a');
    expect(await ctx.cast(screen), true);
    await ctx.remote.play([film('a')], start: 0);
    final play = ctx.receiver.words(1);
    expect(play, isNot(contains('headers')));
    expect(play['url'], 'http://server/Videos/a/master.m3u8?PlaySessionId=run-a&ApiKey=cast-token-1');
    ctx.receiver.say(6, {'state': 1, 'time': 25});
    await ctx.time.settle();
    await ctx.casts.signOut();
    expect(ctx.receiver.codes.last, 4);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('a receiver that lists Matroska and HEVC gets the file and reports its place and volume separately', (
    ctx,
  ) async {
    ctx.receiver = PretendedFCast(
      version: 4,
      fingerprint: 'key',
      formats: Flat([
        null,
        ['mkv', 'hls'],
        ['h264', 'h265'],
        ['flac', 'aac'],
      ]),
    );
    offer(ctx, 'a', file: 'mkv');
    await ctx.choose(secure, film('a'));
    final profile = (ctx.server.to('/Items/a/PlaybackInfo').single.body as Json)['DeviceProfile'] as Json;
    expect((profile['DirectPlayProfiles'] as List).first, containsPair('Container', 'mkv'));
    expect((profile['DirectPlayProfiles'] as List).first, containsPair('VideoCodec', 'h264,hevc'));
    ctx.receiver
      ..flat(4, [1])
      ..flat(3, [0.75])
      ..flat(4, [2])
      ..flat(2, [minute, minute * 30]);
    await ctx.time.settle();
    expect(ctx.remote.position, minute);
    expect(ctx.remote.duration, minute * 30);
    expect(ctx.remote.volume, 75);
    expect(ctx.remote.isWaiting, isFalse);
    expect(ctx.isOn.value, true);
    ctx.isOn.value = false;
    expect(ctx.remote.item!.id, 'a');
    ctx.receiver.flat(23, [5]);
    await ctx.time.settle();
    expect(ctx.last!.trouble, CastTrouble.stopped);
  });

  check('a failed key check or unsupported conversion never sends a stream', (ctx) async {
    ctx.receiver = PretendedFCast(version: 4);
    expect(await ctx.choose(secure), false);
    expect(ctx.missed!.trouble, CastTrouble.unanswered);
    ctx.receiver = PretendedFCast(
      version: 4,
      fingerprint: 'key',
      formats: Flat([
        null,
        ['mp4'],
        ['h264'],
        ['aac'],
      ]),
    );
    offer(ctx, 'a');
    await ctx.choose(secure);
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect(ctx.receiver.codes, [11, 20]);
    expect(ctx.last!.trouble, CastTrouble.refused);
  });

  check('a receiver with no HLS gets a file without track choices', (ctx) async {
    ctx.receiver = PretendedFCast(
      version: 4,
      fingerprint: 'key',
      formats: Flat([
        ['http'],
        ['mp4'],
        ['h264'],
        ['aac'],
      ]),
    );
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(secure, film('a'));
    expect(ctx.remote.can(GeneralCommandType.setSubtitleStreamIndex), false);
    expect(ctx.remote.can(GeneralCommandType.setAudioStreamIndex), false);
    expect(ctx.receiver.codes, [11, 20, 20]);
  });

  check('a receiver without HTTP never gets an HTTP address', (ctx) async {
    ctx.receiver = PretendedFCast(
      version: 4,
      fingerprint: 'key',
      formats: Flat([
        ['https'],
      ]),
    );
    await ctx.choose(secure);
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect(ctx.server.to('/Items/a/PlaybackInfo'), isEmpty);
    expect(ctx.receiver.codes, [11, 20]);
  });

  check('a receiver cannot play from a server that only this computer reaches', (ctx) async {
    ctx.restart(address: 'http://localhost');
    expect(await ctx.choose(screen), false);
    expect(ctx.missed!.trouble, CastTrouble.outOfReach);
    expect(ctx.receiver.sent, isEmpty);
  });

  check('stopping while the server signs the receiver in leaves nothing there', (ctx) async {
    final held = Completer<Object?>();
    ctx.server.answers['POST /QuickConnect/Initiate'] = held;
    await ctx.choose(screen);
    final play = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    ctx.sut.release();
    held.complete({'Code': 'code', 'Secret': 'secret'});
    await play;
    await ctx.time.settle();
    expect(ctx.receiver.codes, isNot(contains(1)));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('next, previous, adding a title and the end near the last second use the same queue', (ctx) async {
    for (final id in ['a', 'b', 'c']) {
      offer(ctx, id, file: 'mp4');
    }
    await ctx.choose(screen);
    await ctx.remote.play([film('a'), film('b')], start: 0);
    await ctx.remote.add([film('c')], isNext: true);
    await ctx.remote.next();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/c/'));
    await ctx.remote.previous();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/a/'));
    ctx.receiver
      ..say(15, {'playData': ctx.receiver.words(1)})
      ..say(6, {'state': 1, 'time': 2300})
      ..say(19, {
        'event': {'type': 1, 'item': ctx.receiver.words(1)},
      });
    await ctx.time.settle();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/c/'));
  });

  check('choosing a receiver starts nothing, even the question waits for a title', (ctx) async {
    ctx.answer = false;
    ctx.isOn.value = false;
    expect(await ctx.choose(screen), isTrue);
    expect(ctx.receiver.codes, [11, 14, 17]);
    expect(ctx.tokens, {'t1'});
    expect(ctx.lines, 0);
    expect(ctx.last!.step, CastStep.ready);
    expect(ctx.questions, isEmpty);
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect(ctx.questions.single, isA<DoubtQuestion>());
    expect(ctx.receiver.codes, [11, 14, 17]);
    await ctx.time.settle();
    expect(ctx.ended, ['cast-token-1']);
  }, hasGoogle: true);

  check('an episode goes on from the same place, with the sign-in in a header, then the next one follows', (ctx) async {
    offer(ctx, 'a', file: 'mp4');
    offer(ctx, 'b', file: 'mp4');
    ctx.bitrate = 5000000;
    await ctx.choose(screen);
    expect(await ctx.remote.play([film('a'), film('b')], start: 0, from: minute), isTrue);
    final play = ctx.receiver.words(1);
    expect(play['time'], 60);
    expect(play['container'], 'video/mp4');
    expect(play['url'], startsWith('http://server/Videos/a/stream.mp4?'));
    expect(play['url'], isNot(contains('ApiKey')));
    expect((play['headers'] as Json)['Authorization'], allOf(contains('cast-token-1'), isNot(contains('"t1"'))));
    final request = ctx.server.to('/Items/a/PlaybackInfo').single;
    expect((request.body as Json)['MaxStreamingBitrate'], 5000000);
    ctx.receiver.say(6, {'state': 1, 'time': 61});
    await ctx.time.settle();
    expect(ctx.remote.item!.id, 'a');
    expect(ctx.remote.queue.value.items.length, 2);
    expect(ctx.remote.position, minute + second);
    await ctx.remote.pause();
    ctx.receiver.say(6, {'state': 2, 'time': 62});
    await ctx.time.settle();
    expect(ctx.remote.isPlaying, isFalse);
    await ctx.remote.unpause();
    await ctx.remote.seekTo(minute * 2);
    await ctx.remote.setVolume(25);
    await ctx.remote.toggleMute();
    await ctx.remote.toggleMute();
    expect(ctx.receiver.words(8)['volume'], 0.25);
    expect(ctx.receiver.words(5)['time'], 120);
    expect(ctx.receiver.codes, containsAllInOrder([2, 3, 5, 8]));
    ctx.receiver.say(6, {'state': 1, 'time': 121});
    await ctx.time.pass(progressReportInterval);
    expect((ctx.server.to('/Sessions/Playing/Progress').last.body as Json)['PositionTicks'], (second * 121).inTicks);
    ctx.receiver.say(19, {
      'event': {'type': 1, 'item': ctx.receiver.words(1)},
    });
    await ctx.time.settle();
    expect(ctx.receiver.words(1)['url'], contains('/Videos/b/'));
    ctx.receiver.say(15, {'playData': ctx.receiver.words(1)});
    ctx.receiver.say(6, {'state': 1, 'time': 4});
    await ctx.time.settle();
    await ctx.sut.letGo();
    await ctx.time.settle();
    expect(ctx.receiver.codes.last, 4);
    expect((ctx.server.to('/Sessions/Playing/Stopped').last.body as Json)['PositionTicks'], (second * 4).inTicks);
    expect(ctx.ended, ['cast-token-1']);
  });

  check('changing tracks asks for HLS from the same second without either token in the address', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen);
    await ctx.remote.play([film('a')], start: 0);
    ctx.receiver.say(6, {'state': 1, 'time': 32});
    await ctx.time.settle();
    expect(ctx.remote.subtitleStreams.length, 2);
    await ctx.remote.selectAudio(2);
    await ctx.remote.selectSubtitle(3);
    final play = ctx.receiver.words(1);
    expect(play['container'], 'application/vnd.apple.mpegurl');
    expect(play['url'], 'http://server/Videos/a/master.m3u8?PlaySessionId=run-a');
    expect(play['time'], 32);
    final body = ctx.server.to('/Items/a/PlaybackInfo').last.body! as Json;
    expect(body['AudioStreamIndex'], 2);
    expect(body['SubtitleStreamIndex'], 3);
    expect(body['EnableDirectPlay'], false);
    expect(body['EnableDirectStream'], false);
    await ctx.remote.selectSubtitle(null);
    expect((ctx.server.to('/Items/a/PlaybackInfo').last.body as Json)['SubtitleStreamIndex'], -1);
  });

  check('a live channel opens on FCast with no seek or track buttons', (ctx) async {
    offer(ctx, 'live', live: true);
    final channel = BaseItemDto.of(id: 'live', type: BaseItemKind.tvChannel);
    expect(den.findObstacle(channel), CastTrouble.live);
    expect(screen.findObstacle(channel), isNull);
    await ctx.choose(screen, channel);
    expect(ctx.receiver.words(1)['time'], 0);
    ctx.receiver.say(6, {'state': 1, 'duration': 200});
    await ctx.time.settle();
    expect(ctx.remote.playState.canSeek, false);
    expect(ctx.remote.can(GeneralCommandType.setAudioStreamIndex), false);
    await ctx.remote.seekTo(minute);
    expect(ctx.receiver.codes, isNot(contains(5)));
    await ctx.remote.stop();
    expect((ctx.server.to('/Sessions/Playing/Stopped').last.body as Json)['LiveStreamId'], 'channel');
  });

  check('giving up a song reports the place before ending the sign-in', (ctx) async {
    offer(ctx, 'song', file: 'mp3');
    await ctx.choose(screen, BaseItemDto(newSong('song')));
    expect(ctx.receiver.words(1)['container'], 'audio/mpeg');
    expect(ctx.receiver.words(1)['url'], contains('/Audio/song/stream.mp3'));
    ctx.receiver.say(6, {'state': 1, 'time': 42});
    await ctx.time.settle();
    ctx.sut.release(isChosen: true);
    await ctx.time.settle();
    expect((ctx.server.to('/Sessions/Playing/Stopped').last.body as Json)['PositionTicks'], (second * 42).inTicks);
    expect(ctx.receiver.cutOff, isTrue);
    expect(ctx.receiver.codes, isNot(contains(4)));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('another sender is asked about and left alone when they take over', (ctx) async {
    ctx.receiver = PretendedFCast(
      playing: {
        'url': 'other',
        'metadata': {'title': 'News'},
      },
    );
    offer(ctx, 'a', file: 'mp4');
    await ctx.choose(screen);
    ctx.answer = false;
    expect(await ctx.remote.play([film('a')], start: 0), false);
    expect((ctx.questions.last as InsteadQuestion).title, 'News');
    expect(ctx.receiver.codes, isNot(contains(1)));
    ctx.answer = true;
    await ctx.remote.play([film('a')], start: 0);
    ctx.receiver.say(15, {
      'playData': {'url': 'something else'},
    });
    await ctx.time.settle();
    expect(ctx.sut.current.value, isNull);
    expect(ctx.last!.trouble, CastTrouble.gone);
    expect(ctx.receiver.codes, isNot(contains(4)));
    expect(ctx.ended, ['cast-token-1']);
  });

  check('another sender starting while Jellyfin prepares a film keeps their place', (ctx) async {
    final pending = Completer<Object?>();
    offer(ctx, 'a');
    final answer = ctx.server.answers['POST /Items/a/PlaybackInfo'];
    ctx.server.answers['POST /Items/a/PlaybackInfo'] = pending;
    await ctx.choose(screen);
    final start = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    ctx.receiver.say(15, {
      'playData': {'url': 'other'},
    });
    await ctx.time.settle();
    pending.complete(answer);
    expect(await start, false);
    expect(ctx.receiver.codes, isNot(contains(1)));
  });

  check('a late stream after stop never reaches the receiver', (ctx) async {
    final pending = Completer<Object?>();
    offer(ctx, 'a');
    final answer = ctx.server.answers['POST /Items/a/PlaybackInfo'];
    ctx.server.answers['POST /Items/a/PlaybackInfo'] = pending;
    await ctx.choose(screen);
    final start = ctx.remote.play([film('a')], start: 0);
    await ctx.time.settle();
    await ctx.remote.stop();
    pending.complete(answer);
    expect(await start, false);
    expect(ctx.receiver.codes, isNot(contains(1)));
  });

  check('an error, a film that never comes and a lost line are reported', (ctx) async {
    offer(ctx, 'a');
    await ctx.choose(screen, film('a'));
    ctx.receiver.say(9, {'message': 'error'});
    await ctx.time.settle();
    expect(ctx.last!.trouble, CastTrouble.gaveUp);
    await ctx.remote.play([film('a')], start: 0);
    await ctx.time.pass(castPatience);
    expect(ctx.receiver.codes.last, 4);
    expect(ctx.last!.trouble, CastTrouble.gaveUp);
    ctx.receiver.hangUp();
    await ctx.time.settle();
    expect(ctx.last!.trouble, CastTrouble.gone);
  });
}
