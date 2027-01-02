import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'elsewhere_context.dart';
import 'fakes.dart';
import 'playback_director_test.dart' show FakeDirector;
import 'queue_player_test.dart' show TestContext, newItem;

void main() {
  late TestContext ctx;
  late Notes notes;
  setUp(() {
    ctx = TestContext();
    notes = Notes(ctx.server);
  });

  group('a TV that was off', () {
    for (final isBefore12 in [false, true]) {
      test('gives up what was finished elsewhere, which stays watched'
          '${isBefore12 ? ' on a server before version 12' : ''}', () async {
        ctx = TestContext();
        notes = Notes(ctx.server, isBefore12: isBefore12);
        await ctx.leave();
        expect(notes.at('e1'), (8, false));
        notes.finish('e1');

        await ctx.turnOn();
        await ctx.wait(const Duration(seconds: 30));

        expect(ctx.phase, QueuePhase.idle);
        expect(notes.at('e1'), (0, true));
        expect(ctx.starts, 0);
      });
    }

    test('leaves the pages at the next episode then', () async {
      await ctx.leave();
      notes.finish('e1');

      await ctx.turnOn();

      final last = ctx.sut.lastPlayed.value!;
      expect((last.item.id, last.upNext?.id, last.position), ('e1', 'e2', Duration.zero));
      expect(last.isOver('e1'), isTrue);
      expect(last.played, {'e1'});
    });

    test('leaves them at the one that somebody is in by now', () async {
      await ctx.leave();
      notes
        ..finish('e1')
        ..finish('e2')
        ..note('e3', leftAt);

      await ctx.turnOn();

      final last = ctx.sut.lastPlayed.value!;
      expect((last.upNext?.id, last.position), ('e3', leftAt));
      expect(last.played, {'e1', 'e2'});
    });

    test('has nothing to go on with once all of them were seen', () async {
      await ctx.leave();
      ['e1', 'e2', 'e3'].forEach(notes.finish);

      await ctx.turnOn();

      expect(ctx.phase, QueuePhase.idle);
      expect(ctx.sut.lastPlayed.value!.upNext, isNull);
    });

    for (final (what, place) in [('further on', furtherAt), ('further back', Duration(minutes: 3))]) {
      test('waits where somebody has got to elsewhere, $what', () async {
        final told = <PlaybackNotice>[];
        ctx.playback.notices.listen(told.add);
        await ctx.leave();
        notes.note('e1', place);

        await ctx.turnOn();

        expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.paused, place));
        expect(told, [PlaybackNotice.watchedElsewhere]);
        expect(notes.at('e1'), (place.inMinutes, false));
        await ctx.sut.unpause();
        await pumpEventQueue();
        expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.playing, place));
        expect(told, hasLength(1));
      });
    }

    test('waits where it was left when nobody has watched it since', () async {
      final told = <PlaybackNotice>[];
      ctx.playback.notices.listen(told.add);
      await ctx.leave();

      await ctx.turnOn();

      expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.paused, leftAt));
      expect(ctx.server.to('/UserItems/e1/UserData'), hasLength(1));
      expect(told, isEmpty);
    });

    test('takes no old mark for a new one when it was left close to its start', () async {
      notes.finish('e1');
      await ctx.leave(place: const Duration(seconds: 40));

      await ctx.turnOn();

      expect((ctx.phase, ctx.place), (QueuePhase.open, const Duration(seconds: 40)));
    });

    test('gives up what had only just begun and was finished elsewhere', () async {
      await ctx.leave(place: const Duration(seconds: 40));
      notes.finish('e1');

      await ctx.turnOn();

      expect(ctx.phase, QueuePhase.idle);
    });

    test('still shows the credits it was left in, which the server has as watched', () async {
      const place = Duration(minutes: 19);
      await ctx.leave(place: place);
      expect(notes.at('e1'), (0, true));

      await ctx.turnOn();

      expect((ctx.phase, ctx.place), (QueuePhase.open, place));
    });

    test('has nobody wait for long', () async {
      await ctx.leave();
      final answer = Completer<Object?>();
      ctx.server.answers['GET /UserItems/e1/UserData'] = answer;
      ctx
        ..now = ctx.now.add(const Duration(hours: 2))
        ..sut.resume();
      var isShown = false;

      unawaited(ctx.sut.showAgain().then((_) => isShown = true));
      await Future<void>.delayed(elsewhereLimit + const Duration(milliseconds: 200));
      await pumpEventQueue();

      expect((isShown, ctx.place), (true, leftAt));
      notes.finish('e1');
      answer.complete(notes.of('e1'));
      await pumpEventQueue();
      expect(ctx.phase, QueuePhase.idle);
    });

    test('asks again once the server is there', () async {
      await ctx.leave();
      notes.finish('e1');
      final info = ctx.server.answers['POST /Items/e1/PlaybackInfo'];
      final note = ctx.server.answers['GET /UserItems/e1/UserData'];
      ctx.server.answers.addAll({
        'POST /Items/e1/PlaybackInfo': const ServerUnreachable('off'),
        'GET /UserItems/e1/UserData': const ServerUnreachable('off'),
      });
      await ctx.turnOn();
      expect(ctx.playback.state.value.phase, PlaybackPhase.failed);

      ctx.server.answers.addAll({'POST /Items/e1/PlaybackInfo': info, 'GET /UserItems/e1/UserData': note});
      await ctx.sut.retry();
      await pumpEventQueue();

      expect(ctx.phase, QueuePhase.idle);
      expect(notes.at('e1'), (0, true));
    });

    test('goes on from the newest place for whoever presses Play before it is known', () async {
      await ctx.leave();
      notes.note('e1', furtherAt);
      final answer = Completer<Object?>();
      ctx.server.answers['GET /UserItems/e1/UserData'] = answer;
      ctx.now = ctx.now.add(const Duration(hours: 2));
      ctx.sut.resume();
      final shown = ctx.sut.showAgain();

      final pressed = ctx.sut.unpause();
      await pumpEventQueue();
      answer.complete(notes.of('e1'));
      await (shown, pressed).wait;
      await pumpEventQueue();

      expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.playing, furtherAt));
    });

    test('stays where somebody has gone to since', () async {
      await ctx.leave();
      notes.note('e1', furtherAt);
      final answer = Completer<Object?>();
      ctx.server.answers['GET /UserItems/e1/UserData'] = answer;
      ctx.sut.resume();
      final shown = ctx.sut.showAgain();
      await pumpEventQueue();

      await ctx.sut.seekTo(const Duration(minutes: 2));
      answer.complete(notes.of('e1'));
      await shown;
      await pumpEventQueue();

      expect(ctx.place, const Duration(minutes: 2));
    });

    test('no longer offers the next episode when that was seen', () async {
      await ctx.watch();
      await ctx.finishItem();
      expect(ctx.phase, QueuePhase.upNext);
      await ctx.turnOff();
      notes.finish('e2');

      await ctx.turnOn();

      expect(ctx.phase, QueuePhase.idle);
      expect(ctx.sut.lastPlayed.value!.upNext?.id, 'e3');
    });

    test('still offers the next episode when nobody has seen that', () async {
      await ctx.watch();
      await ctx.finishItem();
      await ctx.turnOff();

      await ctx.turnOn();

      expect(ctx.phase, QueuePhase.upNext);
    });

    test('goes by the version that was on, also where the film was watched before', () async {
      final sources = [
        for (final id in ['e1', 'v2'])
          {...(newItem('e1')['MediaSources']! as List<Object?>).single! as Map<String, Object?>, 'Id': id},
      ];
      final film = {...newItem('e1', type: 'Movie'), 'MediaSources': sources};
      notes.finish('e1');
      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = {'PlaySessionId': 'e1', 'MediaSources': sources};
      ctx.server.answers['GET /Items/e1'] = () => {...film, 'UserData': notes.of('e1')};
      await ctx.sut.play(BaseItemDto(film), tracks: const TrackChoice(sourceId: 'v2'));
      await ctx.playUpTo(const Duration(seconds: 1));
      await ctx.playUpTo(leftAt);
      await ctx.turnOff();
      notes
        ..finish('e1')
        ..note('v2', leftAt);

      await ctx.turnOn();

      expect((ctx.phase, ctx.place), (QueuePhase.open, leftAt));
    });
  });

  group('what is paused in sight', () {
    Future<void> pause() async {
      await ctx.watch();
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 11));
      ctx.server.requests.clear();
    }

    test('is over once it was finished elsewhere, and stays watched', () async {
      await pause();
      notes.finish('e1');

      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      expect(ctx.phase, QueuePhase.idle);
      expect(notes.at('e1'), (0, true));
      expect(ctx.server.to('/Sessions/Playing/Stopped').single.body, containsPair('Failed', true));
    });

    test('stays watched for whoever stops it once more as it goes', () async {
      await pause();
      notes.finish('e1');
      ctx.sut.state.listen((state) => state.phase == QueuePhase.idle ? unawaited(ctx.sut.stop()) : null);

      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      expect(notes.at('e1'), (0, true));
    });

    test('notes the place of the next title again', () async {
      await pause();
      notes.finish('e1');
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      await ctx.watch(id: 'e2');
      await ctx.sut.stop();
      await pumpEventQueue();

      expect(notes.at('e2'), (8, false));
    });

    test('goes to where somebody has stopped elsewhere', () async {
      final told = <PlaybackNotice>[];
      ctx.playback.notices.listen(told.add);
      await pause();
      notes.note('e1', furtherAt);

      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.paused, furtherAt));
      // Nobody is there yet.
      expect(told, isEmpty);
      await ctx.sut.unpause();
      expect(told, [PlaybackNotice.watchedElsewhere]);
    });

    test('says no more of its place while the same person is in it elsewhere', () async {
      await pause();
      notes
        ..others = [elsewhere()]
        ..note('e1', leftAt);
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      notes.note('e1', furtherAt);

      for (var i = 0; i < 4; i++) {
        await ctx.wait(const Duration(seconds: 11));
      }

      expect((ctx.phase, notes.at('e1')), (QueuePhase.open, (furtherAt.inMinutes, false)));
      await ctx.sut.unpause();
      expect((ctx.playback.state.value.phase, ctx.place), (PlaybackPhase.playing, furtherAt));
      ctx.player.current.position = furtherAt + const Duration(minutes: 1);
      await ctx.wait(const Duration(minutes: 1));
      expect(notes.at('e1'), (furtherAt.inMinutes + 1, false));
      expect(ctx.starts, 1);
    });

    test('leaves the place of somebody who is in it elsewhere when it is left', () async {
      await pause();
      notes.others = [elsewhere()];
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      notes.note('e1', furtherAt);

      await ctx.sut.stop();
      await pumpEventQueue();

      expect(notes.at('e1'), (furtherAt.inMinutes, false));
    });

    for (final (who, other) in [
      ('somebody else is in it', elsewhere(userId: 'q')),
      ('the same person is in another title', elsewhere(itemId: 'e2')),
      ('it is paused there too', elsewhere(isPaused: true)),
    ]) {
      test('still says where it is while $who', () async {
        await pause();
        notes.others = [other];
        ctx.sut.hearOfElsewhere(marked('e1'));
        await pumpEventQueue();
        ctx.server.requests.clear();

        await ctx.wait(const Duration(seconds: 11));

        expect(ctx.server.to('/Sessions/Playing/Progress'), hasLength(1));
      });
    }

    test('is looked at again after the line to the server was gone', () async {
      await pause();
      notes.finish('e1');

      ctx.sut.hearOfElsewhere(const LibraryChange.anything());
      await pumpEventQueue();

      expect(ctx.phase, QueuePhase.idle);
    });

    test('has nothing to do with other titles', () async {
      await pause();
      notes.finish('e2');

      ctx.sut.hearOfElsewhere(marked('e2'));
      await pumpEventQueue();

      expect(ctx.phase, QueuePhase.open);
      expect(ctx.server.requests, isEmpty);
    });
  });

  test('what plays is left alone', () async {
    await ctx.watch();
    notes.finish('e1');
    ctx.server.requests.clear();

    ctx.sut.hearOfElsewhere(marked('e1'));
    await pumpEventQueue();

    expect((ctx.phase, ctx.playback.state.value.phase), (QueuePhase.open, PlaybackPhase.playing));
    expect(ctx.server.requests, isEmpty);
  });

  for (final (what, prepare) in <(String, void Function(TestContext))>[
    ('is watched together', (ctx) => ctx.sut.director = FakeDirector()),
    ('is not to be noted', (ctx) => ctx.sut.isUnnoted.value = true),
  ]) {
    test('asks about nothing that $what', () async {
      await ctx.watch();
      prepare(ctx);
      await ctx.turnOff();

      await ctx.turnOn();

      expect(ctx.server.to('/UserItems/e1/UserData'), isEmpty);
      expect(ctx.phase, QueuePhase.open);
    });
  }

  group('an app that the device had ended', () {
    late MemoryStore store;
    setUp(() => store = MemoryStore());

    Future<TestContext> startAgain({void Function()? meanwhile}) async {
      await ctx.watch();
      await ctx.sut.suspend();
      await Comeback(store: store, accountId: 'p', player: ctx.sut, logger: ctx.logger).leave();
      await pumpEventQueue();
      meanwhile?.call();
      final next = TestContext();
      next.server.answers.addAll(ctx.server.answers);
      await Comeback(store: store, accountId: 'p', player: next.sut, logger: next.logger).startAgain();
      await pumpEventQueue();
      return next;
    }

    test('does not bring back what was finished elsewhere', () async {
      final next = await startAgain(meanwhile: () => notes.finish('e1'));

      expect(next.phase, QueuePhase.idle);
      expect(notes.at('e1'), (0, true));
    });

    test('brings it back where somebody has got to elsewhere', () async {
      final next = await startAgain(meanwhile: () => notes.note('e1', furtherAt));

      expect((next.playing, next.place), ('e1', furtherAt));
    });

    test('trusts itself where the server has not heard the last of it', () async {
      final next = await startAgain(meanwhile: () => notes.note('e1', leftAt - const Duration(seconds: 10)));

      expect((next.playing, next.place), ('e1', leftAt));
    });
  });
}
