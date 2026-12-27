import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'growing_session_test.dart' show FakeRelay;
import 'fakes.dart' show HeldTimers;
import 'playback_test.dart' show testCapabilities;
import 'pretended_tv.dart';
import 'queue_player_test.dart' as queue show TestContext, newItem;

const _second = Duration(seconds: 1);
const _moment = Duration(milliseconds: 100);

/// The seconds of the pictures that came after a jump to [to], from second 20 on.
Future<List<int>> _jump(TvContext ctx, int to, {Duration wait = const Duration(seconds: 3)}) async {
  await ctx.seek(Duration(seconds: to));
  await ctx.time.pass(wait);
  return ctx.player.current.places;
}

void main() {
  group('a jump ahead in a film on a player that starts with the next picture it can', () {
    for (final (to, every, places) in [
      (1101, 5, [1105, 1100]),
      (1102, 5, [1105, 1100]),
      (1103, 5, [1105]),
      (1104, 5, [1105]),
      (1105, 5, [1105]),
      (2871, 10, [2880, 2870]),
      (2879, 10, [2880]),
      (47, 10, [50, 40]),
      (25, 4, [28, 24]),
    ]) {
      test('to $to, where that is possible every $every seconds, comes to ${places.last}', () async {
        final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * every);

        expect(await _jump(ctx, to), places);
        expect(ctx.sut.position.value, greaterThan(_second * places.last));
        expect(ctx.sut.position.value, lessThan(_second * (places.last + 5)));
      });
    }

    test('brings the right picture as soon as the player says where it is, and one question later', () async {
      final ctx = await TvContext.play();
      final asked = ctx.now;

      await _jump(ctx, 1101);

      final [first, second] = ctx.player.current.pictures;
      final PretendedTv(:seekTime, :echo) = ctx.player;
      expect(first.at.difference(asked), seekTime);
      expect(second.at.difference(first.at), lessThanOrEqualTo(echo + landingRest + seekTime));
    });

    test('is asked about for no longer than a moment', () async {
      final ctx = await TvContext.play();
      Future<int> count() async {
        final before = ctx.player.current.questions;
        await ctx.time.pass(_second * 10);
        return ctx.player.current.questions - before;
      }

      final usual = await count();
      await _jump(ctx, 1101);

      expect(await count(), usual);
    });

    test('is noticed later when the player takes long to say where it is', () async {
      final ctx = await TvContext.play(prepare: (tv) => tv.echo = _second * 2);

      expect(await _jump(ctx, 1101, wait: const Duration(seconds: 5)), [1105, 1100]);
    });

    test('that was made in a pause comes to the right place once the film goes on', () async {
      final ctx = await TvContext.play();
      await ctx.time.run(ctx.sut.pause);
      await _jump(ctx, 1101, wait: const Duration(minutes: 5));

      await ctx.time.run(ctx.sut.play);
      await ctx.time.pass(const Duration(seconds: 3));

      expect(ctx.player.current.places, [1105, 1100]);
    });

    test('tells the server nothing of the wrong place', () async {
      final ctx = await TvContext.play();

      await _jump(ctx, 1101, wait: const Duration(seconds: 30));
      await ctx.time.run(ctx.sut.stop);

      final told = [
        for (final path in ['/Sessions/Playing/Progress', '/Sessions/Playing/Stopped'])
          for (final body in ctx.bodies(path)) (body['PositionTicks']! as int) ~/ _second.inTicks,
      ];
      expect(told.where((place) => place > 1000).first, 1101);
      expect(told.where((place) => place > 1101 && place < 1110), isEmpty);
      expect(told.last, inInclusiveRange(1128, 1130));
    });

    test('that is refused leaves the film and its chapters where they were', () async {
      final ctx = await TvContext.play(container: 'ts', canConvert: false);
      ctx.player.current.canSeek = false;

      await _jump(ctx, 1101);

      expect(ctx.sut.position.value, lessThan(_second * 30));
      expect(ctx.sut.place, ctx.sut.position.value);
      expect(ctx.player.sessions, hasLength(1));
    });

    test('counts as made only as long as the picture is near', () async {
      final ctx = await TvContext.play(canConvert: false, prepare: (tv) => tv.every = _second * 40);

      await _jump(ctx, 75, wait: _second * 2);

      expect(ctx.sut.position.value.inSeconds, inInclusiveRange(41, 43));
      expect(ctx.sut.place, ctx.sut.position.value);
    });

    test('is over once the film goes back a little after a pause', () async {
      final ctx = await TvContext.play();
      await _jump(ctx, 1101, wait: _second);
      await ctx.time.run(ctx.sut.pause);
      await ctx.time.run(() async => unawaited(ctx.sut.returnTo(_second * 1090)));
      await ctx.time.pass(_second);

      await ctx.time.run(() async => unawaited(ctx.sut.play()));
      await ctx.time.pass(_second * 3);

      expect(ctx.player.current.places, [1105, 1100, 1090]);
      expect(ctx.sut.place, ctx.sut.position.value);
    });

    test('is left alone where a group waits for whoever is late', () async {
      final ctx = await TvContext.play();
      await ctx.time.run(() async => unawaited(ctx.sut.seekTo(_second * 1101, canEndLater: true)));
      await ctx.time.pass(_second * 3);

      expect(ctx.player.current.places, [1105]);
    });

    test('is left alone when the player is not known for that', () async {
      final ctx = await TvContext.play(capabilities: testCapabilities);

      expect(await _jump(ctx, 1101), [1105]);
    });

    test('is not asked for again when it took long, because that would take as long', () async {
      final ctx = await TvContext.play(prepare: (tv) => tv.seekTime = _second * 4);

      expect(await _jump(ctx, 1101, wait: _second * 12), [1105]);
    });

    test('is not asked for again in a file without an index, where every jump takes long', () async {
      final ctx = await TvContext.play(container: 'ts');

      expect(await _jump(ctx, 1101), [1105]);
    });

    test('is asked for no more than twice when that leads nowhere', () async {
      final ctx = await TvContext.play(prepare: (tv) => tv.isAlwaysPast = true);

      expect(await _jump(ctx, 1101, wait: _second * 30), [1105, 1105]);
      expect(ctx.sut.position.value, greaterThan(_second * 1130));
    });

    group('that leads back to before it began', () {
      Future<List<int>> press(TvContext ctx, {required int from}) async {
        ctx.sut.position.value = ctx.player.current.position = _second * from;
        ctx.player.current.pictures.clear();
        await ctx.press(_second * 5);
        await ctx.time.pass(_second * 3);
        return ctx.player.current.places;
      }

      test('does so once in a film, and longer ones are still right', () async {
        final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * 10);

        expect(await press(ctx, from: 102), [110, 100, 110]);
        expect(await press(ctx, from: 202), [210]);
        expect(await _jump(ctx, 1101), [210, 1110, 1100]);
      });

      test('does so twice where the picture can start even less often', () async {
        final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * 15);

        expect(await press(ctx, from: 92), [105, 90, 105]);
        expect(await press(ctx, from: 182), [195, 180, 195]);
        expect(await press(ctx, from: 272), [285]);
      });

      test('says nothing about the next film', () async {
        final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * 10);
        await press(ctx, from: 102);

        await ctx.time.run(() => ctx.sut.start(ctx.item));
        await ctx.time.pass(_second * 20);

        expect(await press(ctx, from: 202), [210, 200, 210]);
      });
    });

    test('does not hold up the next one', () async {
      final ctx = await TvContext.play();
      await ctx.seek(_second * 1101);
      await ctx.time.pass(ctx.player.seekTime + _moment);
      final asked = ctx.now;

      await _jump(ctx, 2001);

      expect(ctx.player.current.places, [1105, 2005, 2000]);
      expect(ctx.player.current.pictures[1].at.difference(asked), ctx.player.seekTime);
    });
  });

  group('a press ahead', () {
    for (var late = 0; late < 500; late += 50) {
      test('gets ahead when the player is asked where it is $late ms later than usual', () async {
        final ctx = await TvContext.play(
          until: _second * 20 + Duration(milliseconds: late),
          prepare: (tv) => tv.every = _second * 15,
        );
        ctx.sut.position.value = ctx.player.current.position = _second * 30;

        await ctx.press(_second * 10);
        await ctx.time.pass(_second * 3);

        expect(ctx.player.current.places, [45, 30, 45]);
      });
    }

    group('gets ahead after all from where a picture starts, one every 15 seconds,', () {
      Future<TvContext> press({Duration echo = const Duration(milliseconds: 300)}) async {
        final ctx = await TvContext.play(
          prepare: (tv) => tv
            ..every = _second * 15
            ..echo = echo,
        );
        ctx.sut.position.value = ctx.player.current.position = _second * 30;
        await ctx.press(_second * 10);
        return ctx;
      }

      test('when the player takes long to say where it is', () async {
        final ctx = await press(echo: _second * 2);
        await ctx.time.pass(_second * 10);

        expect(ctx.player.current.places, [45, 30, 45]);
      });

      test('when the line gets slow after the first jump', () async {
        final ctx = await press();
        await ctx.time.pass(ctx.player.seekTime);
        ctx.player.seekTime = _second * 2;
        await ctx.time.pass(_second * 10);

        expect(ctx.player.current.places, [45, 30, 45]);
      });
    });

    for (final every in [2, 4, 5, 7, 10, 15]) {
      for (final step in [2, 5, 10, 30]) {
        test('of $step seconds always gets ahead when pictures can start every $every', () async {
          final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * every);

          for (var press = 0; press < 12; press++) {
            final before = ctx.place;
            await ctx.press(_second * step);
            await ctx.time.pass(_second * 2.3);

            expect(ctx.place - _second * 2.3, greaterThan(before), reason: 'press ${press + 1} at $before');
          }
        });

        for (final (name, presses) in [('one', 1), ('two quick ones', 2)]) {
          test('of $step seconds, $name, gets ahead from where a picture starts, every $every', () async {
            final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * every);
            final start = _second * every * 2;
            ctx.sut.position.value = ctx.player.current.position = start;

            for (var press = 0; press < presses; press++) {
              await ctx.press(_second * step);
              await ctx.time.pass(_moment);
            }
            await ctx.time.pass(_second * 2);

            expect(ctx.player.current.pictures.last.place, greaterThan(start));
          });
        }

        for (final rest in [50, 200, 400, 700]) {
          test('of $step seconds adds to the one $rest ms before when pictures can start every $every', () async {
            final ctx = await TvContext.play(prepare: (tv) => tv.every = _second * every);
            final before = ctx.place;

            for (var press = 0; press < 6; press++) {
              await ctx.press(_second * step);
              await ctx.time.pass(Duration(milliseconds: rest));
            }
            await ctx.time.pass(_second * 4);

            expect(ctx.place, greaterThan(before + _second * step * 6 - _second * max(every, 2)));
          });
        }
      }
    }
  });

  group('someone who went ahead to a place, and sees the last seconds before it,', () {
    late queue.TestContext ctx;

    /// Has gone from the beginning to minute 5, and sees what comes four seconds earlier.
    Future<void> begin({List<Map<String, Object?>> segments = const []}) async {
      ctx = queue.TestContext(capabilities: tvCapabilities);
      final item = queue.newItem('e1');
      final source = {
        ...(item['MediaSources']! as List<Object?>).first! as Map<String, Object?>,
        'HasSegments': true,
        'MediaStreams': [
          {'Type': 'Video', 'Index': 0, 'Codec': 'h264'},
        ],
      };
      ctx.server.answers.addAll({
        'GET /Items/e1': {
          ...item,
          'MediaSources': [source],
        },
        'POST /Items/e1/PlaybackInfo': {
          'PlaySessionId': 'e1',
          'MediaSources': [source],
        },
        'GET /MediaSegments/e1': {'Items': segments},
      });
      await ctx.sut.play(BaseItemDto(item));
      await ctx.wait(Duration.zero);
      ctx.player.current.landing = _second * 296;
    }

    test('is in the chapter that begins there, and so gets to the next one', () async {
      await begin();
      ctx.sut.chapters.value = [
        for (final minute in [0, 5, 12])
          Chapter(
            name: '$minute',
            start: Duration(minutes: minute),
          ),
      ];
      final timers = HeldTimers();
      final sut = Scrubber(player: ctx.sut, profile: ctx.profile, steady: () => timers.elapsed);
      timers.run(() => sut.moveToChapter(1));
      timers.fire();
      await pumpEventQueue();
      await ctx.wait(_second);
      expect(ctx.sut.playback.position.value, _second * 296);

      timers.run(() => sut.moveToChapter(1));
      expect(sut.target.value, const Duration(minutes: 12));
      sut.cancel();

      timers.run(() => sut.moveToChapter(-1));
      expect(sut.target.value, Duration.zero);
    });

    test('gets a whole step further with the next press, and back from what is seen', () async {
      await begin();
      final timers = HeldTimers();
      final sut = Scrubber(player: ctx.sut, profile: ctx.profile, steady: () => timers.elapsed);
      Duration press(int direction) {
        timers.run(() => sut.move(direction));
        final target = sut.target.value!;
        sut.cancel();
        return target;
      }

      await ctx.sut.seekTo(_second * 300);
      await ctx.wait(_second);
      expect(ctx.sut.playback.position.value, _second * 296);

      expect(press(1), _second * 330);
      expect(press(-1), _second * 286);

      await ctx.sut.seekBy(_second * 30);
      expect(ctx.sut.playback.position.value, _second * 330);
    });

    for (final (name, action) in [('asked to', SegmentAction.ask), ('that is always', SegmentAction.skip)]) {
      test('has passed over the intro, $name, and is not offered that again', () async {
        await begin(
          segments: [
            {'Type': 'Intro', 'StartTicks': 0, 'EndTicks': const Duration(minutes: 5).inTicks},
          ],
        );
        ctx.person.segmentAction(MediaSegmentType.intro).value = action;
        await ctx.wait(Duration.zero);
        await ctx.sut.acceptOffer();
        await ctx.wait(_second);
        expect(ctx.sut.playback.position.value, _second * 296);
        expect(ctx.sut.offer.value, isNull);

        ctx.player.current.position = _second * 298;
        await ctx.wait(_second);

        expect(ctx.sut.offer.value, isNull);
        expect(ctx.player.current.log.where((entry) => entry.startsWith('seek')), ['seek 300']);
      });
    }
  });

  group('a jump ahead in a film that comes in pieces of six seconds', () {
    Future<(TvContext, FakeRelay)> play({bool isDown = false}) async {
      final relay = FakeRelay()
        ..seconds = List.filled(400, 6)
        ..isComplete = true
        ..isDown = isDown;
      final ctx = await TvContext.play(
        isDirect: false,
        relay: relay,
        prepare: (tv) => tv
          ..every = _second * 6
          ..isAlwaysPast = true,
      );
      return (ctx, relay);
    }

    test('goes to the start of the piece that the place is in', () async {
      final (ctx, _) = await play();

      expect(await _jump(ctx, 1101), [1098]);
      expect(ctx.player.current.log, contains('seek 1098'));
    });

    for (final (name, rest) in [('quick ones', _moment), ('ones that wait for the picture', _second)]) {
      test('adds up with the presses before, $name', () async {
        final (ctx, _) = await play();
        ctx.sut.position.value = ctx.player.current.position = _second * 18;

        for (var press = 0; press < 3; press++) {
          await ctx.press(_second * 10);
          await ctx.time.pass(ctx.player.seekTime + rest);
        }

        expect(ctx.player.current.places.last, 48);
        expect(ctx.sut.position.value, lessThan(_second * 50));
      });
    }

    test('goes on to the next piece when there is no other start ahead', () async {
      final (ctx, _) = await play();
      expect(ctx.place.inSeconds, 20);

      expect(await _jump(ctx, 22), [24]);
    });

    test('goes where it was asked to at once when the list is slow, and only the next one is better', () async {
      final (ctx, relay) = await play();
      relay.holdReads = Completer();
      final asked = ctx.now;
      expect(await _jump(ctx, 1101), [1104]);
      expect(
        ctx.player.current.pictures.single.at.difference(asked),
        lessThanOrEqualTo(aheadListLimit + ctx.player.seekTime),
      );

      relay.holdReads!.complete();
      await ctx.time.settle();
      expect(await _jump(ctx, 1200 + 1), [1104, 1200]);
    });

    test('is not asked for again, because the server would have to begin anew for that', () async {
      final (ctx, _) = await play(isDown: true);

      expect(await _jump(ctx, 1101), [1104]);
    });
  });
}
