import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'elsewhere_context.dart';
import 'fakes.dart' show HeldTimers, MemoryStore;
import 'queue_player_test.dart' show TestContext, newItem;

/// Titles that somebody watched here while the server was out of reach.
class _Here implements TitlesHere {
  final untold = <String>{};

  @override
  ({MediaSourceInfo source, Uri uri})? findFile(String itemId, {String? version, int? audioIndex}) => null;

  @override
  bool isUntold(String id) => untold.contains(id);
}

void main() {
  late TestContext ctx;
  late Notes notes;
  void begin(TestContext next, {Notes Function(TestContext ctx)? noting}) {
    ctx = next;
    notes = (noting ?? (ctx) => Notes(ctx.server))(ctx);
  }

  setUp(() => begin(TestContext()));

  Future<void> pause() async {
    await ctx.watch();
    await ctx.sut.pause();
    await ctx.wait(const Duration(seconds: 2));
    await ctx.wait(const Duration(seconds: 11));
    ctx.server.requests.clear();
  }

  /// For what waits for longer than a test should.
  void testHeld(String what, Future<void> Function(HeldTimers timers) body) => test(what, () {
    final timers = HeldTimers();
    return timers.run(() => body(timers));
  });

  /// The server takes the question when the TV is on again, and does not answer for as long as anybody waits.
  Future<void> turnOnUnanswered(HeldTimers timers) async {
    notes.held = Completer();
    ctx
      ..now = ctx.now.add(const Duration(hours: 2))
      ..sut.resume();
    final shown = ctx.sut.showAgain();
    await timers.elapse(elsewhereLimit);
    await shown;
    await pumpEventQueue();
  }

  Future<void> wait({int times = 3}) async {
    for (var i = 0; i < times; i++) {
      await ctx.wait(const Duration(seconds: 11));
    }
  }

  group('while nobody knows what happened elsewhere', () {
    for (final isBefore12 in [false, true]) {
      final before = isBefore12 ? ' before version 12' : '';
      test('a paused TV says nothing of its place once the server is back$before', () async {
        begin(TestContext(), noting: (ctx) => Notes(ctx.server, isBefore12: isBefore12));
        await pause();
        notes.isOff = true;
        await wait();
        notes
          ..finish('e1')
          ..isOff = false;

        await wait();

        expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
      });

      test('one that came on without an answer says nothing either$before', () async {
        begin(TestContext(), noting: (ctx) => Notes(ctx.server, isBefore12: isBefore12));
        await ctx.leave();
        notes.finish('e1');
        final note = ctx.server.answers['GET /UserItems/e1/UserData'];
        ctx.server.answers['GET /UserItems/e1/UserData'] = const ServerUnreachable('off');
        await ctx.turnOn();
        expect((ctx.on, ctx.place), (PlaybackPhase.paused, leftAt));
        await wait();
        expect(notes.at('e1'), (0, true));
        expect(ctx.starts, 0);

        ctx.server.answers['GET /UserItems/e1/UserData'] = note;
        await wait(times: 1);

        expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
      });
    }

    test('a paused TV goes on telling once it is known that nothing has', () async {
      await pause();
      notes.isOff = true;
      await wait();
      notes.isOff = false;
      await wait(times: 2);
      ctx.server.requests.clear();

      await wait(times: 1);

      expect(ctx.told('/Progress').single, containsPair('PositionTicks', leftAt.inTicks));
    });

    testHeld('whoever goes on by then is where they are', (timers) async {
      await ctx.leave();
      await turnOnUnanswered(timers);
      await ctx.sut.unpause();
      notes.finish('e1');

      notes.held!.complete();
      await pumpEventQueue();

      expect(ctx.on, PlaybackPhase.playing);
    });

    test('its own report does not come between the question and the answer', () async {
      await pause();
      notes
        ..held = Completer()
        ..finish('e1');
      ctx.sut.hearOfElsewhere(marked('e1'));
      await wait(times: 2);
      expect(notes.at('e1'), (0, true));

      notes.held!.complete();
      await pumpEventQueue();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('it is asked once more when something else is heard on the way', () async {
      await pause();
      notes.held = Completer();
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      notes.finish('e1');
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      notes.held!.complete();
      notes.held = null;
      await pumpEventQueue();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });
  });

  group('a server that had a place again after it was seen', () {
    setUp(() => begin(TestContext(), noting: (ctx) => Notes(ctx.server)));

    test('has it as seen once more', () async {
      await ctx.leave();
      // The last that it knew of this device came after that.
      notes
        ..finish('e1')
        ..note('e1', leftAt);
      expect(notes.at('e1'), (8, true));

      await ctx.turnOn();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });
  });

  group('something on here that somebody turns to elsewhere', () {
    test('gives way once it is paused, when that was while it played', () async {
      await ctx.watch();
      notes.others = [elsewhere()];
      ctx.sut.hearOfElsewhere(marked('e1'));
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      notes.note('e1', furtherAt);

      await wait();

      expect(notes.at('e1'), (furtherAt.inMinutes, false));
    });

    for (final (who, pausedAt, isQuiet) in [
      ('came to it later', DateTime.utc(2027, 1, 1, 20), true),
      ('has only opened it', null, true),
      ('has paused it before', DateTime.utc(2027, 1, 1, 18), false),
    ]) {
      test('${isQuiet ? 'gives way' : 'still tells'} while it waits there too, for who $who', () async {
        await pause();
        notes
          ..own = {...notes.own, 'LastPausedDate': DateTime.utc(2027, 1, 1, 19).toIso8601String()}
          ..others = [elsewhere(isPaused: true, pausedAt: pausedAt)];
        ctx.sut.hearOfElsewhere(marked('e1'));
        await pumpEventQueue();
        ctx.server.requests.clear();

        await wait(times: 1);

        expect(ctx.told('/Progress'), hasLength(isQuiet ? 0 : 1));
      });
    }

    test('tells its place again once nobody is in it there any more', () async {
      await pause();
      notes.others = [elsewhere()];
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      notes.others = const [];
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      ctx.server.requests.clear();

      await wait(times: 1);

      expect(ctx.told('/Progress'), hasLength(1));
    });

    test('stays where somebody goes by hand, and bothers the server with none of it', () async {
      await pause();
      notes.others = [elsewhere()];
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      notes.note('e1', furtherAt);
      ctx.server.requests.clear();

      await ctx.sut.seekTo(const Duration(minutes: 2));
      await wait();

      expect((ctx.place, notes.at('e1')), (const Duration(minutes: 2), (furtherAt.inMinutes, false)));
      expect((ctx.starts, ctx.told('/Stopped').length), (0, 0));
    });
  });

  group('what somebody took out of what to go on with', () {
    for (final isOff in [true, false]) {
      test('stays out of it while it waits here${isOff ? ', after the TV was off' : ''}', () async {
        isOff ? await ctx.leave() : await pause();
        notes.forget('e1');

        if (isOff) {
          await ctx.turnOn();
        } else {
          ctx.sut.hearOfElsewhere(marked('e1'));
          await pumpEventQueue();
        }
        await wait();
        expect((ctx.on, ctx.place, notes.at('e1')), (PlaybackPhase.paused, leftAt, (0, false)));
        await ctx.sut.stop();
        await pumpEventQueue();

        expect(notes.at('e1'), (0, false));
      });
    }

    test('is there again for whoever goes on with it', () async {
      await ctx.leave();
      notes.forget('e1');
      await ctx.turnOn();

      await ctx.sut.unpause();
      await ctx.wait(const Duration(seconds: 11));

      // A little before the place, as after any long pause.
      expect(notes.at('e1'), (7, false));
    });
  });

  group('a TV that went off', () {
    test('while the title was still loading does not open what was seen since', () async {
      final item = Completer<Object?>();
      final describe = ctx.server.answers['GET /Items/e1'];
      ctx.server.answers['GET /Items/e1'] = item;
      notes.note('e1', leftAt);
      final opened = ctx.sut.playAll([BaseItemDto(notes.itemOf('e1')), BaseItemDto(newItem('e2'))], from: leftAt);
      await pumpEventQueue();
      await ctx.sut.suspend();
      item.complete(notes.itemOf('e1'));
      await pumpEventQueue();
      notes.finish('e1');
      ctx.server.answers['GET /Items/e1'] = describe;

      await ctx.turnOn();
      await opened;
      await wait();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
      expect(ctx.sut.lastPlayed.value!.upNext?.id, 'e2');
    });

    test('does not open what could not be opened and was seen since', () async {
      notes.note('e1', leftAt);
      final info = ctx.server.answers['POST /Items/e1/PlaybackInfo'];
      final item = ctx.server.answers['GET /Items/e1'];
      final first = BaseItemDto(notes.itemOf('e1'));
      ctx.server.answers.addAll({
        'GET /Items/e1': const ServerUnreachable('off'),
        'POST /Items/e1/PlaybackInfo': const ServerUnreachable('off'),
      });
      await ctx.sut.playAll([first, BaseItemDto(newItem('e2'))], from: leftAt);
      expect(ctx.phase, QueuePhase.failed);
      await ctx.turnOff();
      notes.finish('e1');
      ctx.server.answers.addAll({'GET /Items/e1': item, 'POST /Items/e1/PlaybackInfo': info});

      await ctx.turnOn();
      await ctx.sut.unpause();
      await wait();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('opens nothing when it goes off again while it asks', () async {
      await ctx.leave();
      notes.held = Completer();
      final sessions = ctx.player.sessions.length;
      ctx
        ..now = ctx.now.add(const Duration(hours: 2))
        ..sut.resume();
      final shown = ctx.sut.showAgain();
      await pumpEventQueue();

      await ctx.sut.suspend();
      notes.held!.complete();
      notes.held = null;
      await shown;
      expect(ctx.player.sessions.length, sessions);
      notes.finish('e1');
      await ctx.turnOn();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    testHeld('does not say its old place when it wakes, where that had not got out before', (timers) async {
      await ctx.watch();
      final hear = ctx.server.answers['POST /Sessions/Playing/Stopped'];
      final stopped = Completer<Object?>();
      ctx.server.answers['POST /Sessions/Playing/Stopped'] = (ApiRequest _) => stopped.future;
      final off = ctx.sut.suspend();
      await pumpEventQueue();
      notes.finish('e1');
      ctx.now = ctx.now.add(const Duration(hours: 2));
      ctx.server.answers['POST /Sessions/Playing/Stopped'] = hear;

      ctx.sut.resume();
      final shown = ctx.sut.showAgain();
      stopped.completeError(const ServerUnreachable('asleep'));
      await timers.elapse(const Duration(seconds: 1));
      await (off, shown).wait;
      await pumpEventQueue();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    testHeld('takes a late answer also where opening it has moved it a little', (timers) async {
      await ctx.leave();
      notes.finish('e1');
      await turnOnUnanswered(timers);
      ctx.playback.position.value = leftAt - const Duration(seconds: 5);

      notes.held!.complete();
      await pumpEventQueue();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('asks for nobody who was away for a moment', () async {
      await ctx.leave();
      ctx.now = ctx.now.add(const Duration(seconds: 5));
      ctx.sut.resume();
      notes.held = Completer();

      await ctx.sut.unpause();

      expect(ctx.on, PlaybackPhase.playing);
    });
  });

  group('what an outage cut off', () {
    Future<void> lose() async {
      await ctx.watch();
      await ctx.wait(const Duration(seconds: 11));
      notes.isOff = true;
      await ctx.wait(stallLimit);
    }

    testHeld('does not go on by itself when it was seen elsewhere meanwhile', (timers) async {
      await lose();
      expect(ctx.on, PlaybackPhase.failed);
      notes
        ..finish('e1')
        ..isOff = false;

      await wait(times: 1);
      await timers.elapse(stopRetryDelays.fold(Duration.zero, (sum, delay) => sum + delay));
      await wait();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('does not come back over what somebody has chosen since', () async {
      await lose();
      notes
        ..isOff = false
        ..held = Completer();
      final retried = ctx.sut.retry();
      await pumpEventQueue();
      final other = Completer<Object?>();
      ctx.server.answers['GET /Items/e2'] = other;
      unawaited(ctx.sut.next());
      await pumpEventQueue();

      notes.held!.complete();
      await retried;
      other.complete(newItem('e2'));
      await pumpEventQueue();

      expect((ctx.playing, notes.at('e1')), ('e2', (8, false)));
    });
  });

  testHeld('nobody waits for longer, however often they press Play', (timers) async {
    await ctx.leave();
    notes.held = Completer();
    ctx
      ..now = ctx.now.add(const Duration(hours: 2))
      ..sut.resume();

    unawaited(ctx.sut.unpause());
    await timers.elapse(elsewhereLimit ~/ 2);
    unawaited(ctx.sut.unpause());
    await timers.elapse(elsewhereLimit ~/ 2 - const Duration(milliseconds: 1));
    expect(ctx.on, PlaybackPhase.paused);
    await timers.elapse(const Duration(milliseconds: 1));

    expect(ctx.on, PlaybackPhase.playing);
  });

  test('a card on the start page of a TV opens nothing that was seen', () async {
    await ctx.leave();
    notes
      ..held = Completer()
      ..finish('e1');
    ctx
      ..now = ctx.now.add(const Duration(hours: 2))
      ..sut.resume();
    final shown = ctx.sut.showAgain();
    await pumpEventQueue();

    ctx.sut.ask();
    final pressed = ctx.sut.unpause();
    notes.held!.complete();
    await (shown, pressed).wait;
    await wait();

    expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
  });

  group('the card with the next episode', () {
    Future<void> announce({String id = 'e1'}) async {
      await ctx.watch(id: id);
      await ctx.finishItem();
      await ctx.wait(Duration.zero);
      expect(ctx.phase, QueuePhase.upNext);
    }

    Future<void> leaveAnnounced() async {
      await ctx.turnOff();
      await ctx.turnOn();
      await ctx.wait(const Duration(milliseconds: 500));
    }

    test('stays for short episodes', () async {
      notes.length = const Duration(minutes: 4);
      await ctx.watch(place: const Duration(minutes: 1));
      await ctx.finishItem();
      await ctx.wait(Duration.zero);

      await leaveAnnounced();

      expect(ctx.phase, QueuePhase.upNext);
    });

    test('stays where the queue begins again', () async {
      await ctx.watch(id: 'e3');
      ctx.sut.queue.setRepeat(RepeatMode.repeatAll);
      await ctx.finishItem();
      await ctx.wait(Duration.zero);

      await leaveAnnounced();

      expect((ctx.phase, ctx.sut.queue.state.value.after?.item.id), (QueuePhase.upNext, 'e1'));
    });

    test('stays where that one was begun here before', () async {
      await ctx.watch();
      // The queue has not heard of it.
      notes.note('e2', const Duration(minutes: 3));
      await ctx.finishItem();
      await ctx.wait(Duration.zero);

      await leaveAnnounced();

      expect(ctx.phase, QueuePhase.upNext);
    });

    test('goes once that one was seen elsewhere, also in sight', () async {
      await announce();
      await ctx.sut.pause();
      notes.finish('e2');

      ctx.sut.hearOfElsewhere(marked('e2'));
      await pumpEventQueue();

      expect((ctx.phase, ctx.sut.lastPlayed.value!.upNext?.id), (QueuePhase.idle, 'e3'));
      expect(ctx.sut.lastPlayed.value!.played, {'e1', 'e2'});
    });

    test('leaves the pages where somebody has begun that one elsewhere', () async {
      await announce();
      await ctx.sut.pause();
      notes.note('e2', furtherAt);

      ctx.sut.hearOfElsewhere(marked('e2'));
      await pumpEventQueue();

      final last = ctx.sut.lastPlayed.value!;
      expect((ctx.phase, last.upNext?.id, last.position), (QueuePhase.idle, 'e2', furtherAt));
    });

    test('begins nothing over what was watched elsewhere while the server was away', () async {
      await announce();
      await ctx.turnOff();
      notes
        ..note('e2', furtherAt)
        ..isOff = true;
      await ctx.turnOn();
      for (var i = 0; i < 12; i++) {
        await ctx.wait(const Duration(seconds: 1));
      }
      notes.isOff = false;

      await wait();

      expect(notes.at('e2'), (furtherAt.inMinutes, false));
    });

    test('goes on at once for whoever is there', () async {
      await announce();
      ctx.server.requests.clear();

      await ctx.sut.next();
      await pumpEventQueue();

      expect(ctx.playing, 'e2');
      expect(ctx.server.to('/UserItems/e2/UserData'), isEmpty);
    });
  });

  group('versions of a film', () {
    Future<void> watchVersion(String id, {Duration place = leftAt, int minutes = 20}) async {
      final sources = [
        for (final (source, length) in [('e1', lengthElsewhere), ('v2', Duration(minutes: minutes))])
          {
            ...(newItem('e1')['MediaSources']! as List<Object?>).single! as Map<String, Object?>,
            'Id': source,
            'RunTimeTicks': length.inTicks,
          },
      ];
      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = {'PlaySessionId': 'e1', 'MediaSources': sources};
      ctx.server.answers['GET /Items/e1'] = () => {
        ...newItem('e1', type: 'Movie'),
        'MediaSources': sources,
        'UserData': notes.of('e1'),
      };
      final film = BaseItemDto((ctx.server.answers['GET /Items/e1']! as Object? Function())()! as Map<String, Object?>);
      await ctx.sut.play(film, tracks: TrackChoice(sourceId: id));
      await ctx.playUpTo(const Duration(seconds: 1));
      await ctx.wait(const Duration(seconds: 11));
      await ctx.playUpTo(place);
    }

    setUp(() => begin(TestContext(), noting: (ctx) => Notes(ctx.server, hasVersions: true)));

    test('that was seen elsewhere is over, also where another has a place', () async {
      notes.note('e1', const Duration(minutes: 12));
      await watchVersion('v2');
      await ctx.turnOff();
      notes.finish('v2');

      await ctx.turnOn();

      expect((ctx.phase, notes.at('v2')), (QueuePhase.idle, (0, true)));
    });

    test('that was seen before stays open in its first minutes', () async {
      notes.finish('v2');
      await watchVersion('v2', place: const Duration(seconds: 40));
      await ctx.turnOff();

      await ctx.turnOn();

      expect((ctx.on, ctx.place), (PlaybackPhase.paused, const Duration(seconds: 40)));
    });
  });

  group('a server whose owner has chosen other limits', () {
    test('has what was left in the last part as seen, and it stays open', () async {
      begin(TestContext(), noting: (ctx) => Notes(ctx.server, most: 0.8));
      await ctx.leave(place: const Duration(minutes: 17));
      expect(notes.at('e1'), (0, true));

      await ctx.turnOn();

      expect((ctx.on, ctx.place), (PlaybackPhase.paused, const Duration(minutes: 17)));
    });

    test('has a place in the last part, until that is seen elsewhere', () async {
      begin(TestContext(), noting: (ctx) => Notes(ctx.server, most: 0.95));
      await ctx.leave(place: const Duration(minutes: 18, seconds: 30));
      expect(notes.at('e1'), (18, false));
      notes.finish('e1');

      await ctx.turnOn();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('does not close what is paused there', () async {
      begin(TestContext(), noting: (ctx) => Notes(ctx.server, most: 0.8));
      await ctx.watch(place: const Duration(minutes: 17));
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));

      await wait();

      expect(ctx.on, PlaybackPhase.paused);
    });
  });

  test('a mark that the queue has heard of first is still news', () async {
    await ctx.watch(place: const Duration(seconds: 40));
    await ctx.sut.pause();
    await ctx.wait(const Duration(seconds: 2));
    notes.finish('e1');
    ctx.sut.queue.update((item) => item.id == 'e1' ? BaseItemDto(notes.itemOf('e1')) : item);

    ctx.sut.hearOfElsewhere(marked('e1'));
    await pumpEventQueue();

    expect(ctx.phase, QueuePhase.idle);
  });

  group('what was watched here without the server', () {
    late _Here here;
    setUp(() {
      here = _Here();
      begin(TestContext(here: here));
    });

    test('is newer than the place of the server', () async {
      await ctx.leave(place: furtherAt);
      here.untold.add('e1');
      notes.note('e1', leftAt);

      await ctx.turnOn();

      expect((ctx.on, ctx.place), (PlaybackPhase.paused, furtherAt));
    });

    test('is newer also after the device has ended the app', () async {
      final store = MemoryStore();
      await ctx.watch(place: furtherAt);
      here.untold.add('e1');
      await ctx.sut.suspend();
      await Comeback(store: store, accountId: 'p', player: ctx.sut, logger: ctx.logger).leave();
      await pumpEventQueue();
      notes.note('e1', leftAt);
      final next = TestContext();
      next.server.answers.addAll(ctx.server.answers);

      await Comeback(store: store, accountId: 'p', player: next.sut, logger: next.logger).startAgain();

      expect(next.place, furtherAt);
    });
  });

  group('an app that the device had ended', () {
    late MemoryStore store;
    setUp(() => store = MemoryStore());

    Future<TestContext> startAgain({void Function()? meanwhile, void Function(TestContext next)? prepare}) async {
      await ctx.sut.suspend();
      await Comeback(store: store, accountId: 'p', player: ctx.sut, logger: ctx.logger).leave();
      await pumpEventQueue();
      meanwhile?.call();
      final next = TestContext();
      next.server.answers.addAll(ctx.server.answers);
      prepare?.call(next);
      await Comeback(store: store, accountId: 'p', player: next.sut, logger: next.logger).startAgain();
      await pumpEventQueue();
      return next;
    }

    test('brings back what only this device knows how far it got', () async {
      await ctx.watch();
      await ctx.wait(const Duration(seconds: 11));
      notes.isOff = true;
      await ctx.playUpTo(const Duration(minutes: 10));

      final next = await startAgain(meanwhile: () => notes.isOff = false);

      expect((next.playing, next.place), ('e1', const Duration(minutes: 10)));
    });

    test('does not bring back what had only just begun and was seen elsewhere', () async {
      await ctx.watch(place: const Duration(seconds: 40));

      final next = await startAgain(meanwhile: () => notes.finish('e1'));

      expect((next.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('says so where somebody has got to another place', () async {
      await ctx.watch();
      final said = <PlaybackNotice>[];

      final next = await startAgain(
        meanwhile: () => notes.note('e1', furtherAt),
        prepare: (next) => next.playback.notices.listen(said.add),
      );

      expect(next.place, furtherAt);
      expect(said, [PlaybackNotice.watchedElsewhere]);
    });

    test('keeps what somebody wants to go on with no more to itself', () async {
      await ctx.watch();

      final next = await startAgain(meanwhile: () => notes.forget('e1'));
      for (var i = 0; i < 3; i++) {
        await next.wait(const Duration(seconds: 11));
      }

      expect((next.place, notes.at('e1')), (leftAt, (0, false)));
    });

    test('brings back a long song, of which the server has no place', () async {
      final song = {...newItem('e1', type: 'Audio'), 'RunTimeTicks': const Duration(hours: 1).inTicks};
      ctx.server.answers['GET /Items/e1'] = song;
      await ctx.sut.playAll([BaseItemDto(song)]);
      await ctx.playUpTo(const Duration(seconds: 1));
      await ctx.playUpTo(leftAt);

      final next = await startAgain(meanwhile: () => notes.finish('e1'));

      expect((next.playing, next.place), ('e1', leftAt));
      expect(next.server.to('/UserItems/e1/UserData'), isEmpty);
    });
  });

  group('an audiobook that the TV took the player from', () {
    Future<void> listen() async {
      final book = {...newItem('e1', type: 'AudioBook'), 'MediaType': 'Audio'};
      ctx.server.answers['GET /Items/e1'] = book;
      await ctx.sut.playAll([BaseItemDto(book)]);
      await ctx.playUpTo(const Duration(seconds: 1));
      await ctx.wait(const Duration(seconds: 11));
      await ctx.playUpTo(leftAt);
      await ctx.turnOff();
    }

    Future<void> comeBack() async {
      ctx.now = ctx.now.add(musicReturnLimit - const Duration(minutes: 1));
      ctx.sut.resume();
      await ctx.sut.showAgain();
      await pumpEventQueue();
    }

    test('goes on where somebody has got to elsewhere', () async {
      await listen();
      notes.note('e1', furtherAt);

      await comeBack();

      expect((ctx.on, ctx.place), (PlaybackPhase.playing, furtherAt));
    });

    test('goes on by itself where nobody has', () async {
      await listen();

      await comeBack();

      expect(ctx.on, PlaybackPhase.playing);
      expect(ctx.place, greaterThan(leftAt - const Duration(minutes: 1)));
    });

    test('is over once it was heard elsewhere', () async {
      await listen();
      notes.finish('e1');

      await comeBack();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });
  });

  group('what was held back because the time was over', () {
    Future<void> holdBack() async {
      await ctx.watch();
      await ctx.wait(const Duration(seconds: 11));
      await ctx.sut.holdBack();
      await pumpEventQueue();
      expect((ctx.phase, notes.at('e1')), (QueuePhase.failed, (8, false)));
      await ctx.turnOff();
    }

    test('does not open again once it was seen elsewhere', () async {
      await holdBack();
      notes.finish('e1');

      await ctx.turnOn();
      await ctx.sut.unpause();
      await wait();

      expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
    });

    test('goes on where somebody has got to elsewhere', () async {
      await holdBack();
      notes.note('e1', furtherAt);

      await ctx.turnOn();
      await ctx.sut.unpause();
      await pumpEventQueue();

      expect((ctx.on, ctx.place), (PlaybackPhase.playing, furtherAt));
    });

    test('goes on where it was left where nobody has', () async {
      await holdBack();

      await ctx.turnOn();
      await ctx.sut.unpause();
      await pumpEventQueue();

      expect((ctx.on, ctx.place), (PlaybackPhase.playing, leftAt));
    });
  });

  group('a film in two files', () {
    Future<void> watchFilm() async {
      final film = {...newItem('e1', type: 'Movie'), 'PartCount': 2};
      ctx.server.answers['GET /Items/e1'] = () => {...film, 'UserData': notes.of('e1')};
      ctx.server.answers['GET /Videos/e1/AdditionalParts'] = {
        'Items': [
          {...newItem('e2', type: 'Video'), 'PartCount': 2},
        ],
      };
      await ctx.sut.play(BaseItemDto(film));
      await ctx.playUpTo(const Duration(seconds: 1));
      await ctx.playUpTo(leftAt);
      expect(ctx.queued, 'e1 e2');
      await ctx.turnOff();
    }

    test('leads to the second one where somebody is in it elsewhere', () async {
      await watchFilm();
      notes
        ..finish('e1')
        ..note('e2', furtherAt);

      await ctx.turnOn();

      final last = ctx.sut.lastPlayed.value!;
      expect((ctx.phase, last.upNext?.id, last.position), (QueuePhase.idle, 'e2', furtherAt));
    });

    test('is over once both were seen', () async {
      await watchFilm();
      notes
        ..finish('e1')
        ..finish('e2');

      await ctx.turnOn();

      expect(ctx.phase, QueuePhase.idle);
      expect(ctx.sut.lastPlayed.value!.upNext, isNull);
    });
  });

  test('a picture that comes back does so only after the server was asked', () async {
    await ctx.watch();
    ctx.sut.hidePicture(PictureHiding.unseen);
    await pumpEventQueue();
    await ctx.leave();
    ctx.sut.hidePicture(PictureHiding.unseen);
    await ctx.turnOff();
    notes.finish('e1');
    ctx
      ..now = ctx.now.add(const Duration(hours: 2))
      ..sut.resume()
      ..sut.showPicture();

    await ctx.sut.showAgain();
    await pumpEventQueue();

    expect((ctx.phase, notes.at('e1'), ctx.starts), (QueuePhase.idle, (0, true), 0));
  });

  test('nothing is said of another device at a place that somebody has chosen by hand', () async {
    final said = <PlaybackNotice>[];
    ctx.playback.notices.listen(said.add);
    await pause();
    notes.note('e1', furtherAt);
    ctx.sut.hearOfElsewhere(marked('e1'));
    await pumpEventQueue();
    expect(ctx.place, furtherAt);

    await ctx.sut.playFrom(const Duration(minutes: 2));
    await pumpEventQueue();

    expect(ctx.on, PlaybackPhase.playing);
    expect(said, isEmpty);
  });
}
