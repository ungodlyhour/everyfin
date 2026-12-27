import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'growing_session_test.dart' show FakeRelay;
import 'live_tv_context.dart';
import 'playback_director_test.dart' show FakeDirector;
import 'playback_test.dart' show FakeSession;
import 'playback_test.dart' as playback show TestContext;
import 'queue_player_test.dart' show TestContext, newItem;

const _left = Duration(minutes: 5);
const _kept = Arrival(kept: Duration(seconds: 12));

Duration _before(int seconds) => _left - Duration(seconds: seconds);

extension on TestContext {
  Playback get playback => sut.playback;

  FakeSession get session => player.current;

  Duration get place => playback.position.value;

  /// The places that the player was sent to, in seconds, and when it was told to play.
  List<String> get orders => [
    for (final order in session.log)
      if (order.startsWith('seek') || order == 'play') order,
  ];

  /// Has watched the first five minutes in one go. A player that keeps what it played says so.
  Future<void> watch({bool isKept = true, String type = 'Movie', Map<String, Object?> data = const {}}) async {
    server.answers['GET /Items/e1'] = {...newItem('e1', type: type), ...data};
    await sut.play(BaseItemDto({...newItem('e1', type: type), ...data}));
    session.arrival = isKept ? _kept : const Arrival();
    await playUpTo(const Duration(milliseconds: 500));
    await playUpTo(_left);
    session.log.clear();
    server.requests.clear();
  }

  /// Nobody is there for so long.
  Future<void> rest(Duration pause) async {
    await pumpEventQueue();
    await wait(pause);
  }

  Future<void> pauseFor(Duration pause) async {
    await sut.pause();
    await rest(pause);
  }

  /// What the server was told last.
  Map<String, Object?> get told => server.to('/Sessions/Playing/Progress').last.body! as Map<String, Object?>;
}

void main() {
  group('after a pause', () {
    for (final (pause, back) in [
      (const Duration(seconds: 59), 0),
      (const Duration(minutes: 1), 3),
      (const Duration(minutes: 5), 6),
      (const Duration(minutes: 20), 10),
      (const Duration(days: 1), 10),
    ]) {
      test('of $pause a film goes on $back seconds earlier', () async {
        final ctx = TestContext();
        await ctx.watch();

        await ctx.pauseFor(pause);
        await ctx.sut.unpause();
        await pumpEventQueue();

        expect(ctx.place, _before(back));
        expect(ctx.orders, [if (back > 0) 'seek ${_before(back).inSeconds}', 'play']);
        expect(ctx.told, containsPair('PositionTicks', _before(back).inTicks));
        expect(ctx.told, containsPair('IsPaused', false));
      });
    }

    test('a player that keeps what it played stays where it is until somebody presses play', () async {
      final ctx = TestContext();
      await ctx.watch();

      await ctx.pauseFor(const Duration(hours: 1));

      expect(ctx.orders, isEmpty);
      expect(ctx.place, _left);
    });

    test('a player that keeps nothing goes back while nobody waits for it', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);

      await ctx.pauseFor(const Duration(minutes: 1));
      expect(ctx.orders, ['seek ${_before(3).inSeconds}']);

      await ctx.rest(const Duration(minutes: 5));
      await ctx.rest(const Duration(minutes: 5));
      expect(ctx.orders, ['seek ${_before(3).inSeconds}', 'seek ${_before(6).inSeconds}']);
      expect(ctx.place, _left);
      expect(ctx.told, containsPair('PositionTicks', _left.inTicks));
      expect(ctx.told, containsPair('IsPaused', true));

      ctx.session.log.clear();
      await ctx.sut.unpause();
      await pumpEventQueue();
      expect(ctx.orders, ['play']);
      expect(ctx.place, _before(6));
      expect(ctx.told, containsPair('PositionTicks', _before(6).inTicks));
    });

    test('a player that keeps less than it takes goes back beforehand as well', () async {
      final ctx = TestContext();
      await ctx.watch();
      ctx.session.arrival = const Arrival(kept: Duration(seconds: 5));

      await ctx.pauseFor(const Duration(minutes: 1));
      expect(ctx.orders, isEmpty);

      await ctx.rest(const Duration(minutes: 5));
      expect(ctx.orders, ['seek ${_before(6).inSeconds}']);
    });

    test('whoever stops instead has left where they paused', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      await ctx.pauseFor(const Duration(minutes: 30));

      await ctx.sut.stop();
      await pumpEventQueue();

      final stopped = ctx.server.to('/Sessions/Playing/Stopped').last.body! as Map<String, Object?>;
      expect(stopped, containsPair('PositionTicks', _left.inTicks));
    });

    test('a player may begin close to the place, where a picture is whole and there at once', () async {
      for (final (pause, early, late) in [(1, 7, 1), (5, 4, 4), (20, 0, 8)]) {
        final ctx = TestContext();
        await ctx.watch();

        await ctx.pauseFor(Duration(minutes: pause));
        await ctx.sut.unpause();

        // From 10 to 2 seconds before the place where it was left.
        expect(ctx.session.room, (early: Duration(seconds: early), late: Duration(seconds: late)));

        await ctx.sut.seekBy(const Duration(minutes: 1));
        expect(ctx.session.room, (early: Duration.zero, late: Duration.zero), reason: 'somebody chose that place');
      }
    });

    test('it goes back once, and again only after the next long pause', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 1));
      await ctx.sut.unpause();
      await ctx.playUpTo(_left);
      ctx.session.log.clear();

      await ctx.pauseFor(const Duration(seconds: 30));
      await ctx.sut.unpause();
      expect(ctx.orders, ['play']);

      await ctx.pauseFor(const Duration(seconds: 90));
      await ctx.sut.unpause();
      expect(ctx.place, _before(3));
    });

    test('a pause pressed before it is there holds', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 1));
      final onTheWay = ctx.session.holdSeek = Completer();

      final going = ctx.sut.unpause();
      await pumpEventQueue();
      await ctx.sut.pause();
      onTheWay.complete();
      await going;

      expect(ctx.orders, isNot(contains('play')));
      expect(ctx.playback.state.value.phase, PlaybackPhase.paused);
    });

    test('play pressed while a player is still on its way back waits until it is there', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      final onTheWay = ctx.session.holdSeek = Completer();
      await ctx.pauseFor(const Duration(minutes: 1));
      expect(ctx.orders, ['seek ${_before(3).inSeconds}']);

      final going = ctx.sut.unpause();
      await pumpEventQueue();
      expect(ctx.orders, isNot(contains('play')), reason: 'the old place would be heard first');
      expect(ctx.place, _left);

      onTheWay.complete();
      await going;
      expect(ctx.orders, ['seek ${_before(3).inSeconds}', 'play']);
      expect(ctx.place, _before(3));
    });

    test('whoever pauses again before it is there has not gone on', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      final onTheWay = ctx.session.holdSeek = Completer();
      await ctx.pauseFor(const Duration(minutes: 1));

      final going = ctx.sut.unpause();
      await pumpEventQueue();
      await ctx.sut.pause();
      onTheWay.complete();
      await going;
      expect(ctx.place, _left);
      expect(ctx.told, containsPair('PositionTicks', _left.inTicks));

      ctx.session.log.clear();
      await ctx.sut.unpause();
      expect(ctx.orders, ['play']);
      expect(ctx.place, _before(3));
    });

    test('whoever takes it back while the player is on its way goes on at the very spot', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      final onTheWay = ctx.session.holdSeek = Completer();
      await ctx.pauseFor(const Duration(minutes: 1));

      ctx.person.isSteppingBack.value = false;
      final going = ctx.sut.unpause();
      await pumpEventQueue();
      onTheWay.complete();
      await going;

      expect(ctx.orders, ['seek ${_before(3).inSeconds}', 'seek ${_left.inSeconds}', 'play']);
      expect(ctx.place, _left);
    });

    test('the player is not asked again what it keeps once somebody waits', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 1));
      ctx.session.holdArrival = Completer();

      await ctx.sut.unpause().timeout(const Duration(seconds: 1));

      expect(ctx.orders, ['seek ${_before(3).inSeconds}', 'play']);
    });

    test('a jump that somebody makes meanwhile ends at the very place', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 5));
      final onTheWay = ctx.session.holdSeek = Completer();
      final going = ctx.sut.unpause();
      await pumpEventQueue();
      expect(ctx.session.room!.early, isNot(Duration.zero));

      final jump = ctx.sut.seekTo(const Duration(minutes: 9));
      onTheWay.complete();
      await (going, jump).wait;

      expect(ctx.place, const Duration(minutes: 9));
      expect(ctx.session.room, (early: Duration.zero, late: Duration.zero));
    });

    test('a jump that the player refuses loses nothing', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      ctx.session.canSeek = false;
      await ctx.pauseFor(const Duration(minutes: 1));

      await ctx.sut.unpause();
      await pumpEventQueue();

      expect(ctx.playback.state.value.phase, PlaybackPhase.playing);
      expect(ctx.place, _left);
      expect(ctx.player.sessions, hasLength(1));
    });
  });

  group('every way of going on', () {
    final ways = <String, Future<void> Function(TestContext ctx)>{
      'play': (ctx) => ctx.sut.unpause(),
      'the same key again': (ctx) => ctx.sut.togglePause(),
    };
    for (final MapEntry(key: name, value: goOn) in ways.entries) {
      test('$name goes back', () async {
        final ctx = TestContext();
        await ctx.watch();
        await ctx.pauseFor(const Duration(minutes: 5));

        await goOn(ctx);

        expect(ctx.place, _before(6));
        expect(ctx.orders, ['seek ${_before(6).inSeconds}', 'play']);
      });
    }

    test('goes back also after a call', () async {
      final ctx = TestContext();
      await ctx.watch();
      ctx.session.emit(const PlayerInterrupted(isBrief: true));
      await ctx.rest(const Duration(minutes: 5));

      ctx.session.emit(const PlayerReleased());
      await pumpEventQueue();

      expect(ctx.place, _before(6));
      expect(ctx.orders, ['seek ${_before(6).inSeconds}', 'play']);
    });

    test('goes back where listening to somebody took that long', () async {
      final ctx = TestContext();
      await ctx.watch();

      await ctx.sut.whileQuiet(() => ctx.rest(const Duration(minutes: 1)));

      expect(ctx.place, _before(3));
    });

    test('goes back after the app was out of sight, where the player has to be opened anyway', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.sut.suspend();
      ctx.now = ctx.now.add(const Duration(minutes: 5));
      ctx.sut.resume();

      await ctx.sut.unpause();
      await pumpEventQueue();

      expect(ctx.player.sessions, hasLength(2));
      expect(ctx.session.preparedFor, _before(6));
      expect(ctx.place, _before(6));
    });

    test('goes back once where the picture was shown again first', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 1));
      await ctx.sut.suspend();
      ctx.now = ctx.now.add(const Duration(minutes: 5));
      ctx.sut.resume();
      await ctx.sut.showAgain();
      await pumpEventQueue();
      expect(ctx.session.preparedFor, _before(6));
      expect(ctx.place, _left, reason: 'it has not gone on yet');
      expect(
        ctx.server.to('/Sessions/Playing').last.body,
        allOf(containsPair('PositionTicks', _left.inTicks), containsPair('IsPaused', true)),
      );

      ctx.session.log.clear();
      await ctx.rest(const Duration(minutes: 30));
      expect(ctx.orders, isEmpty);
      await ctx.sut.unpause();

      expect(ctx.orders, ['play']);
      expect(ctx.place, _before(6));
    });

    test('goes back after the server was away', () async {
      final ctx = TestContext();
      await ctx.watch();
      final answer = ctx.server.answers['POST /Items/e1/PlaybackInfo'];
      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = const ServerUnreachable('gone');
      ctx.session.emit(const PlayerFailed('gone'));
      await pumpEventQueue();
      expect(ctx.playback.state.value.phase, PlaybackPhase.failed);

      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = answer;
      ctx.now = ctx.now.add(const Duration(minutes: 1));
      await ctx.sut.unpause();
      await pumpEventQueue();

      expect(ctx.place, _before(3));
    });

    test('goes back once however often the server has to be asked', () async {
      final ctx = TestContext();
      await ctx.watch();
      final answer = ctx.server.answers['POST /Items/e1/PlaybackInfo'];
      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = const ServerUnreachable('gone');
      await ctx.pauseFor(const Duration(minutes: 5));
      ctx.session.emit(const PlayerFailed('gone'));
      for (var time = 0; time < 5; time++) {
        await ctx.rest(const Duration(seconds: 10));
        await ctx.sut.unpause();
        await pumpEventQueue();
        expect(ctx.playback.state.value.phase, PlaybackPhase.failed);
        expect(ctx.place, _left);
      }

      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = answer;
      await ctx.sut.unpause();
      await pumpEventQueue();

      expect(ctx.playback.state.value.phase, PlaybackPhase.playing);
      expect(ctx.session.preparedFor, _before(6));
      expect(ctx.place, _before(6));
    });

    test('goes back where the device had stopped the app meanwhile, as far as that takes no time', () async {
      for (final isKept in [true, false]) {
        final ctx = TestContext();
        await ctx.watch(isKept: isKept);
        await ctx.sut.pause();
        ctx.now = ctx.now.add(const Duration(minutes: 5));

        await ctx.sut.unpause();

        expect(ctx.place, isKept ? _before(6) : _left);
        expect(ctx.orders, [if (isKept) 'seek ${_before(6).inSeconds}', 'play']);
      }
    });

    test('goes back as far as the whole pause asks for where the device stopped the app in the middle of it', () async {
      // Nothing takes no time here that the player has not kept.
      for (final (kept, back) in [(12, 10), (7, 7), (4, 4)]) {
        final ctx = TestContext();
        await ctx.watch();
        ctx.session.arrival = Arrival(kept: Duration(seconds: kept));
        await ctx.pauseFor(const Duration(minutes: 1));
        ctx.now = ctx.now.add(const Duration(minutes: 20));
        ctx.session.holdArrival = Completer();

        await ctx.sut.unpause().timeout(const Duration(seconds: 1));

        expect(ctx.place, _before(back), reason: 'with $kept seconds kept');
        expect(ctx.orders, ['seek ${_before(back).inSeconds}', 'play']);
      }
    });

    test('goes on from where the player went before the device stopped the app', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      await ctx.pauseFor(const Duration(minutes: 1));
      ctx.now = ctx.now.add(const Duration(minutes: 20));

      await ctx.sut.unpause();

      expect(ctx.orders, ['seek ${_before(3).inSeconds}', 'play']);
      expect(ctx.place, _before(3));
    });

    test('goes back in a book that goes on by itself once the app is back', () async {
      final ctx = TestContext();
      await ctx.watch(type: 'AudioBook', data: const {'MediaType': 'Audio'});
      await ctx.sut.suspend();
      ctx.now = ctx.now.add(const Duration(minutes: 5));

      ctx.sut.resume();
      await pumpEventQueue();

      expect(ctx.playback.state.value.phase, PlaybackPhase.playing);
      expect(ctx.place, _before(6));
    });

    test('goes back in a book that is a file, whatever the player keeps', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false, type: 'AudioBook', data: const {'MediaType': 'Audio'});
      await ctx.sut.pause();
      ctx.now = ctx.now.add(const Duration(minutes: 5));

      await ctx.sut.unpause();

      expect(ctx.place, _before(6));
    });
  });

  group('it goes on at the very spot', () {
    Future<void> expectStill(TestContext ctx, Duration place) async {
      ctx.session.log.clear();
      await ctx.pauseFor(const Duration(hours: 1));
      await ctx.sut.unpause();
      expect(ctx.orders, ['play']);
      expect(ctx.place, place);
    }

    test('for whoever moved during the pause', () async {
      for (final isKept in [true, false]) {
        final ctx = TestContext();
        await ctx.watch(isKept: isKept);
        await ctx.pauseFor(const Duration(minutes: 1));
        await ctx.sut.seekTo(const Duration(minutes: 9));
        ctx.session.log.clear();

        await ctx.rest(const Duration(minutes: 30));
        await ctx.sut.unpause();

        expect(ctx.orders, ['play']);
        expect(ctx.place, const Duration(minutes: 9));
      }
    });

    test('for whoever goes on from a place of their own', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 30));

      await ctx.sut.playFrom(const Duration(minutes: 9));

      expect(ctx.orders, ['seek ${const Duration(minutes: 9).inSeconds}', 'play']);
    });

    test('for whoever does not want it', () async {
      final ctx = TestContext()..person.isSteppingBack.value = false;
      await ctx.watch();

      await expectStill(ctx, _left);
    });

    test('with music, whether it has a picture or not', () async {
      for (final (type, data) in [
        ('Audio', const {'MediaType': 'Audio'}),
        ('MusicVideo', const <String, Object?>{}),
      ]) {
        final ctx = TestContext();
        await ctx.watch(type: type, data: data);

        await expectStill(ctx, _left);
      }
    });

    test('for whoever goes over to another film during the pause', () async {
      for (final isKept in [true, false]) {
        final ctx = TestContext();
        await ctx.watch(isKept: isKept);
        await ctx.pauseFor(const Duration(minutes: 30));

        await ctx.playback.start(BaseItemDto(newItem('e2', type: 'Movie')));

        expect(ctx.player.sessions, hasLength(2));
        expect(ctx.session.preparedFor ?? Duration.zero, Duration.zero);
        expect(ctx.place, Duration.zero);
      }
    });

    test('in a group', () async {
      final ctx = TestContext();
      await ctx.watch();
      final director = ctx.sut.director = FakeDirector();
      await ctx.playback.pause();
      await ctx.rest(const Duration(hours: 1));

      await ctx.sut.unpause();
      await ctx.playback.play();

      expect(director.log, ['unpause']);
      expect(ctx.orders, ['play']);
      expect(ctx.place, _left);
    });

    test('for whoever joins a group during the pause', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      await ctx.pauseFor(const Duration(minutes: 1));

      ctx.sut.director = FakeDirector();
      await pumpEventQueue();

      expect(ctx.session.position, _left);
      expect(ctx.place, _left);
    });

    test('for whoever joins one right after going on, before the player has moved', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.sut.pause();
      ctx.now = ctx.now.add(const Duration(minutes: 5));
      final asked = ctx.session.holdArrival = Completer();
      final going = ctx.sut.unpause();
      await pumpEventQueue();

      ctx.sut.director = FakeDirector();
      asked.complete();
      await going;

      expect(ctx.orders, ['play']);
      expect(ctx.place, _left);
    });

    test('for whoever stops after another version was opened during the pause', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.pauseFor(const Duration(minutes: 5));

      await ctx.sut.selectDelivery(Delivery.original);
      await pumpEventQueue();
      expect(ctx.place, _left);
      await ctx.sut.stop();
      await pumpEventQueue();

      final stopped = ctx.server.to('/Sessions/Playing/Stopped').last.body! as Map<String, Object?>;
      expect(stopped, containsPair('PositionTicks', _left.inTicks));
    });

    test('for whoever joins one later, when the player has gone back and says that it kept more since', () async {
      final ctx = TestContext();
      await ctx.watch(isKept: false);
      await ctx.pauseFor(const Duration(minutes: 1));
      ctx.session.arrival = _kept;
      await ctx.rest(const Duration(minutes: 5));

      ctx.sut.director = FakeDirector();
      await pumpEventQueue();

      expect(ctx.session.position, _left);
    });

    test('right after a start, a jump or a skipped intro', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.sut.seekTo(const Duration(minutes: 9));

      await expectStill(ctx, const Duration(minutes: 9));
    });
  });

  group('it goes back no further', () {
    test('than to the last jump', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.sut.seekTo(const Duration(minutes: 9));
      await ctx.playUpTo(const Duration(minutes: 9, seconds: 4));

      await ctx.pauseFor(const Duration(hours: 1));
      await ctx.sut.unpause();

      expect(ctx.place, const Duration(minutes: 9));
    });

    test('than to the end of an intro that was passed over', () async {
      final ctx = TestContext()..person.segmentAction(MediaSegmentType.intro).value = SegmentAction.skip;
      const from = Duration(minutes: 5, seconds: 1), to = Duration(minutes: 6);
      ctx.server.answers['GET /MediaSegments/e1'] = {
        'Items': [
          {'Id': 's', 'ItemId': 'e1', 'Type': 'Intro', 'StartTicks': from.inTicks, 'EndTicks': to.inTicks},
        ],
      };
      final sources = [
        {...(newItem('e1')['MediaSources']! as List<Object?>).single! as Map<String, Object?>, 'HasSegments': true},
      ];
      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = {'PlaySessionId': 'e1', 'MediaSources': sources};
      await ctx.watch(data: {'MediaSources': sources});
      await ctx.playUpTo(from + const Duration(milliseconds: 200));
      expect(ctx.place, to);
      await ctx.playUpTo(to + const Duration(seconds: 5));

      await ctx.pauseFor(const Duration(hours: 1));
      await ctx.sut.unpause();

      expect(ctx.place, to);
    });

    test('than to the beginning', () async {
      final ctx = TestContext();
      await ctx.sut.play(BaseItemDto(newItem('e1', type: 'Movie')));
      ctx.session.arrival = _kept;
      await ctx.playUpTo(const Duration(milliseconds: 500));
      await ctx.playUpTo(const Duration(seconds: 7));

      await ctx.pauseFor(const Duration(hours: 1));
      await ctx.sut.unpause();

      expect(ctx.place, Duration.zero);
    });

    test('than to where the player was opened, as the server would have to begin anew before that', () async {
      final ctx = TestContext();
      await ctx.watch();
      await ctx.sut.selectDelivery(Delivery.original);
      ctx.session.arrival = _kept;
      await ctx.playUpTo(_left + const Duration(seconds: 4));

      await ctx.pauseFor(const Duration(hours: 1));
      await ctx.sut.unpause();

      expect(ctx.place, _left);
    });
  });

  group('in what comes in pieces', () {
    Duration at(int seconds) => Duration(seconds: seconds);

    /// Converted, in pieces of [length] seconds, and watched from the third minute to 5:01.
    Future<playback.TestContext> watch({
      double length = 3,
      bool landsExactly = false,
      int from = 180,
      Completer<void>? list,
    }) async {
      final ctx = playback.TestContext(
        isDirect: false,
        relay: FakeRelay()
          ..seconds = List.filled(1200 ~/ length, length)
          ..holdReads = list
          ..isComplete = true,
        capabilities: PlaybackCapabilities(
          containers: const [],
          video: const [VideoSupport(codec: 'h264', maxLevel: 51)],
          audioCodecs: const ['aac'],
          segmentFormat: SegmentFormat.ts,
          segmentVideoCodecs: const ['h264'],
          segmentAudioCodecs: const ['aac'],
          beginsAnywhere: true,
          landsExactly: landsExactly,
        ),
      );
      await ctx.sut.start(ctx.item, from: at(from));
      await ctx.advance(at(1));
      await ctx.advance(at(300 - from));
      ctx.player.current.log.clear();
      await ctx.sut.pause();
      return ctx;
    }

    test('a player goes to the beginning of one, or it would skip to the next', () async {
      final ctx = await watch();
      expect(ctx.sut.position.value, at(301));

      await ctx.sut.returnTo(at(298), earliest: at(291));

      expect(ctx.player.current.log, contains('seek 297'));
      await ctx.sut.play();
      expect(ctx.sut.position.value, at(297));
    });

    test('it takes the nearest one, and none from before the place that nobody is to go beyond', () async {
      for (final (length, to, place) in [(6.0, 298, 294), (5.0, 298, 295), (5.0, 292, 295), (3.0, 291, 291)]) {
        final ctx = await watch(length: length);

        await ctx.sut.returnTo(at(to), earliest: at(291));

        expect(ctx.player.current.log, contains('seek $place'), reason: 'pieces of $length seconds, for $to');
      }
    });

    test('it stays where no piece begins in between', () async {
      final ctx = await watch(length: 45);

      await ctx.sut.returnTo(at(298), earliest: at(291));
      await ctx.sut.play();

      expect(ctx.player.current.log, isNot(contains(startsWith('seek'))));
      expect(ctx.sut.position.value, at(301));
    });

    test('it goes back to where it was left when a programme turns out to begin in between', () async {
      for (final (isKept, isAsked) in [(true, true), (true, false), (false, true), (false, false)]) {
        final ctx = await watch();
        ctx.player.current.arrival = isKept ? _kept : const Arrival();
        await ctx.sut.returnTo(at(298), earliest: at(291));
        expect(ctx.player.current.position, at(isKept ? 301 : 297));

        // Pieces begin at 4:57 and at 5:00, and the second is too close.
        final asking = ctx.sut.returnTo(at(299), earliest: at(298));
        if (isAsked) {
          await asking;
        }
        await ctx.sut.play();

        final reason = 'kept: $isKept, asked in time: $isAsked';
        // Sent to 5:01, a player would begin with the piece after that. One that has not left stays.
        final place = at(isKept ? 301 : 300);
        expect(ctx.sut.position.value, place, reason: reason);
        expect(ctx.player.current.position, place, reason: reason);
      }
    });

    test('whoever takes it back once the player has left misses nothing', () async {
      final ctx = await watch();
      await ctx.sut.returnTo(at(298), earliest: at(291));

      await ctx.sut.returnTo(null);
      await ctx.sut.play();

      expect(ctx.player.current.log.where((order) => order.startsWith('seek')), ['seek 297', 'seek 300']);
      expect(ctx.sut.position.value, at(300));
    });

    test('one that has it all goes only to where one begins, also when nobody had asked before', () async {
      for (final (length, earliest, place) in [(3.0, 291, 297), (6.0, 291, 294), (6.0, 296, 301), (45.0, 291, 301)]) {
        final ctx = await watch(length: length);
        ctx.player.current.arrival = _kept;

        unawaited(ctx.sut.returnTo(at(298), earliest: at(earliest)));
        await ctx.sut.play();

        expect(ctx.sut.position.value, at(place), reason: 'pieces of $length seconds');
        expect(ctx.player.current.room, anyOf(isNull, (early: Duration.zero, late: Duration.zero)));
      }
    });

    test(
      'a player that is opened again begins where a piece does, and not before the place that nobody is to go beyond',
      () async {
        for (final (length, earliest, place) in [(3.0, 291, 297), (6.0, 291, 294), (6.0, 296, 300)]) {
          final ctx = await watch(length: length);
          await ctx.sut.suspend();
          await ctx.sut.returnTo(at(298), earliest: at(earliest));

          await ctx.sut.play();

          expect(ctx.player.sessions, hasLength(2));
          // Without a piece in reach it begins as ever, with the one that the place is in.
          expect(ctx.player.current.preparedFor, at(place), reason: 'pieces of $length seconds');
          expect(ctx.sut.position.value, at(place));
        }
      },
    );

    test('nobody waits for a list that is not there yet', () async {
      final list = Completer<void>();
      final ctx = await watch(from: 0, list: list);
      ctx.player.current.arrival = _kept;

      unawaited(ctx.sut.returnTo(at(298), earliest: at(291)));
      await ctx.sut.play().timeout(const Duration(seconds: 1));
      list.complete();

      expect(ctx.player.current.log.last, 'play');
      expect(ctx.sut.position.value, at(301));
    });

    test('one that finds every place goes right there', () async {
      final ctx = await watch(length: 6, landsExactly: true);

      await ctx.sut.returnTo(at(298), earliest: at(296));

      expect(ctx.player.current.log, contains('seek 298'));
    });
  });

  test('it learns of a programme that began in between', () async {
    final ctx = playback.TestContext();
    await ctx.sut.start(ctx.item, from: const Duration(minutes: 2));
    await ctx.advance(const Duration(seconds: 1));
    await ctx.advance(const Duration(minutes: 3));
    ctx.player.current.arrival = _kept;
    final left = ctx.sut.position.value;
    await ctx.sut.pause();
    Duration before(int seconds) => left - Duration(seconds: seconds);

    await ctx.sut.returnTo(before(6), earliest: before(10));
    await ctx.sut.returnTo(before(5), earliest: before(5));
    await ctx.sut.play();

    expect(ctx.player.current.room!.early, Duration.zero, reason: 'nothing of the one before');
    expect(ctx.sut.position.value, before(5));
  });

  test('it learns of one only when somebody goes on', () async {
    final ctx = playback.TestContext();
    await ctx.sut.start(ctx.item, from: const Duration(minutes: 2));
    await ctx.advance(const Duration(seconds: 1));
    await ctx.advance(const Duration(minutes: 3));
    ctx.player.current.arrival = _kept;
    final left = ctx.sut.position.value;
    await ctx.sut.pause();
    Duration before(int seconds) => left - Duration(seconds: seconds);

    await ctx.sut.returnTo(before(6), earliest: before(10));
    unawaited(ctx.sut.returnTo(before(3), earliest: before(3)));
    await ctx.sut.play();

    expect(ctx.player.current.room!.early, Duration.zero, reason: 'nothing of the one before');
    expect(ctx.sut.position.value, before(3));
  });

  test('the lines that are spoken at that place are there at once', () async {
    final ctx = playback.TestContext();
    await ctx.sut.start(ctx.item, tracks: const TrackChoice(subtitleIndex: 3));
    await ctx.settle();
    await ctx.advance(const Duration(seconds: 1));
    // The line is there from 1:00 to 2:00.
    await ctx.advance(const Duration(seconds: 121));
    await ctx.sut.pause();
    expect(ctx.sut.subtitle.value.main.isEmpty, isTrue);

    await ctx.sut.returnTo(const Duration(seconds: 119));
    expect(ctx.sut.subtitle.value.main.isEmpty, isFalse, reason: 'the picture is that of 1:59');
    expect(ctx.sut.position.value, const Duration(seconds: 122));

    await ctx.sut.play();
    expect(ctx.sut.subtitle.value.main.isEmpty, isFalse);
  });

  group('on a channel', () {
    /// Watched for a minute up to [place], of the ten that have come in by 12:10, and left alone for twenty. Says how far
    /// back it goes on. The programme of the picture began at [begun].
    Future<Duration> goOnAfter(Duration place, {String? begun}) async {
      final relay = FakeRelay()..seconds = List.filled(200, 3);
      final ctx = LiveTvContext(
        relay: relay,
        answers: {
          'POST /LiveTv/Programs': {
            'Items': [
              if (begun != null)
                {
                  'Id': 'p1',
                  'ChannelId': 'c1',
                  'Name': 'News',
                  'StartDate': begun,
                  'EndDate': '2026-05-01T13:00:00.0000000Z',
                },
            ],
          },
        },
      );
      final timers = HeldTimers();
      final tuned = ctx.now;
      late Duration back;
      await timers.run(() async {
        final player = ctx.queuePlayer;
        ctx.watch;
        await player.play(BaseItemDto(newChannel(1)));

        Future<void> pass(Duration time, {Duration? to}) async {
          ctx.now = ctx.now.add(time);
          ctx.player.current.position = to ?? ctx.player.current.position;
          // The list of the server is read by one and known to the next, and a jump takes a moment.
          for (var tick = 0; tick < 6; tick++) {
            ctx.now = ctx.now.add(growingSeekRest);
            relay.seconds = List.filled((const Duration(minutes: 10) + ctx.now.difference(tuned)).inSeconds ~/ 3, 3);
            await player.tick();
            await timers.elapse(growingSeekRest);
          }
        }

        await pass(const Duration(milliseconds: 500), to: place - const Duration(minutes: 1));
        await pass(const Duration(minutes: 1), to: place);
        final before = player.playback.position.value;
        await player.pause();
        await pass(const Duration(seconds: 30));
        await pass(const Duration(minutes: 20));
        expect(player.playback.position.value, before);
        unawaited(player.unpause());
        await timers.elapse(growingSeekRest);
        back = before - player.playback.position.value;
      });
      return back;
    }

    test('it goes back like a film', () async {
      final back = await goOnAfter(const Duration(minutes: 5));

      expect(back, const Duration(seconds: 10));
    });

    test('it stays in the programme', () async {
      // Ten minutes were there at 12:10, so what was broadcast at 12:05 is five minutes in. How much there is by now is only
      // known to within the time after which the list is read again.
      final back = await goOnAfter(const Duration(minutes: 5, seconds: 5), begun: '2026-05-01T12:05:00.0000000Z');

      expect(back.inMilliseconds, closeTo(5000, 3000));
    });
  });
}
