import 'dart:async';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'elsewhere_context.dart';
import 'fakes.dart';
import 'queue_player_test.dart' show TestContext, newItem;

const _moment = Duration(seconds: 11);
const _credits = Duration(minutes: 19);

/// What this device and the server do by themselves is not to be taken for somebody on another device.
void main() {
  late TestContext ctx;
  late Notes notes;
  void begin({Notes Function(FakeServer server)? noting}) {
    ctx = TestContext();
    notes = (noting ?? Notes.new)(ctx.server);
  }

  setUp(begin);

  void testHeld(String what, Future<void> Function(HeldTimers timers) body) => test(what, () {
    final timers = HeldTimers();
    return timers.run(() => body(timers));
  });

  /// Gets to [place] and tells it.
  Future<void> watchUpTo(Duration place) async {
    await ctx.playUpTo(place);
    await ctx.wait(_moment);
  }

  /// Until the server has had another chance to hear of what it missed, and what was cut off goes on.
  Future<void> waitForServer(HeldTimers timers) async {
    await ctx.wait(_moment);
    await timers.elapse(const Duration(seconds: 10));
    await ctx.wait(_moment);
    await pumpEventQueue();
  }

  Future<void> turnOnAfter(Duration away) async {
    ctx
      ..now = ctx.now.add(away)
      ..sut.resume();
    await ctx.sut.showAgain();
    await pumpEventQueue();
  }

  /// The device ends the app while it is out of sight, and somebody starts it again after [away].
  Future<TestContext> startAgain({
    Duration away = const Duration(hours: 2),
    void Function()? meanwhile,
    void Function(TestContext next)? prepare,
  }) async {
    final store = MemoryStore();
    final suspended = ctx.sut.suspend();
    await Comeback(store: store, accountId: 'p', player: ctx.sut, logger: ctx.logger).leave();
    await suspended;
    await pumpEventQueue();
    meanwhile?.call();
    final next = TestContext()..now = ctx.now.add(away);
    next.server.answers.addAll(ctx.server.answers);
    prepare?.call(next);
    await Comeback(store: store, accountId: 'p', player: next.sut, logger: next.logger).startAgain();
    await pumpEventQueue();
    return next;
  }

  for (final isBefore12 in [false, true]) {
    group('a mark that the server made of a place here, ${isBefore12 ? 'before' : 'since'} version 12,', () {
      setUp(() => begin(noting: (server) => Notes(server, isBefore12: isBefore12)));

      Future<void> lookAtTheEnd() async {
        await ctx.watch();
        await watchUpTo(_credits);
        expect(notes.at('e1'), (0, true));
        await ctx.sut.seekTo(leftAt);
        await watchUpTo(leftAt);
        expect(notes.at('e1'), (8, true));
      }

      testHeld('does not end what an outage cut off', (timers) async {
        await lookAtTheEnd();
        notes.isOff = true;
        await ctx.wait(stallLimit);
        expect(ctx.on, PlaybackPhase.failed);
        notes.isOff = false;

        await waitForServer(timers);

        expect((ctx.phase, ctx.on, notes.at('e1').$1), (QueuePhase.open, PlaybackPhase.playing, 8));
      });

      test('does not keep an app from coming back to it', () async {
        await lookAtTheEnd();

        final next = await startAgain();

        expect((next.playing, next.place), ('e1', leftAt));
      });

      test('does not end what was held back because the time was over', () async {
        await lookAtTheEnd();
        await ctx.sut.holdBack();
        await pumpEventQueue();
        await ctx.turnOff();
        await turnOnAfter(const Duration(hours: 2));

        await ctx.sut.unpause();
        await pumpEventQueue();

        expect((ctx.phase, ctx.place), (QueuePhase.open, leftAt));
      });

      test('does not end what somebody only looked ahead in while it was paused', () async {
        await ctx.watch();
        await ctx.sut.pause();
        for (var i = 0; i < 4; i++) {
          await ctx.wait(_moment);
        }

        await ctx.sut.seekTo(_credits);
        await pumpEventQueue();
        await ctx.sut.seekTo(leftAt);
        await pumpEventQueue();
        ctx.sut.hearOfElsewhere(marked('e1'));
        await pumpEventQueue();
        for (var i = 0; i < 4; i++) {
          await ctx.wait(_moment);
        }

        expect((ctx.phase, ctx.place, notes.at('e1').$1), (QueuePhase.open, leftAt, 8));
      });

      test('leaves what was left in the credits where it is', () async {
        await ctx.watch();
        await watchUpTo(_credits);
        for (var i = 0; i < 3; i++) {
          await ctx.turnOff();
          await turnOnAfter(const Duration(hours: 2));
          ctx.sut.hearOfElsewhere(marked('e1'));
          await pumpEventQueue();
          await ctx.wait(_moment);
          ctx.sut.hearOfElsewhere(const LibraryChange.anything());
          await pumpEventQueue();
        }

        expect((ctx.phase, ctx.place), (QueuePhase.open, _credits));
      });
    });
  }

  group('a server that counts on by itself while it hears nothing', () {
    setUp(() => begin(noting: (server) => Notes(server, isBefore12: true)));

    /// The server hears nothing more of what plays, not even the end.
    Future<void> lose(Duration place) async {
      await ctx.watch(place: place);
      await watchUpTo(place);
      notes.isOff = true;
    }

    void countOn(Duration silence) => notes
      ..isOff = false
      ..countOn('e1', silence);

    for (final (what, left, counted) in [
      ('has it a few minutes further', leftAt, const Duration(minutes: 7)),
      ('has it at its end', const Duration(minutes: 12), const Duration(minutes: 7)),
    ]) {
      testHeld('does not move what an outage cut off when it $what', (timers) async {
        await lose(left);
        await ctx.wait(stallLimit);
        expect(ctx.on, PlaybackPhase.failed);
        ctx.now = ctx.now.add(counted);
        countOn(counted);

        await waitForServer(timers);

        expect(ctx.on, PlaybackPhase.playing);
        // A little before the place, as after any pause.
        expect(ctx.place, allOf(lessThanOrEqualTo(left), greaterThanOrEqualTo(left - pauseStepBacks.last.back)));
      });

      testHeld('does not move what the TV was switched off in when it $what', (timers) async {
        await lose(left);
        final suspended = ctx.sut.suspend();
        await timers.elapse(const Duration(seconds: 30));
        await suspended;
        countOn(counted);

        final shown = turnOnAfter(const Duration(hours: 2));
        await timers.elapse(const Duration(seconds: 10));
        await shown;

        expect((ctx.phase, ctx.place), (QueuePhase.open, left));
      });

      testHeld('does not move what the device has ended when it $what', (timers) async {
        await lose(left);

        final coming = startAgain(meanwhile: () => countOn(counted));
        await timers.elapse(const Duration(seconds: 30));
        final next = await coming;

        expect((next.playing, next.place), ('e1', left));
      });
    }

    testHeld('moves it where somebody has begun it elsewhere since', (timers) async {
      await lose(leftAt);
      await ctx.wait(stallLimit);
      notes
        ..isOff = false
        ..note('e1', furtherAt);
      ctx.now = ctx.now.add(const Duration(minutes: 7));

      await waitForServer(timers);

      // It waits there for whoever comes back to it.
      expect((ctx.on, ctx.place), (PlaybackPhase.paused, furtherAt));
    });

    testHeld('moves it where somebody has got further than it can have counted', (timers) async {
      await lose(const Duration(minutes: 2));
      await ctx.wait(stallLimit);
      notes
        ..isOff = false
        ..goOn('e1', furtherAt);
      ctx.now = ctx.now.add(const Duration(hours: 1));

      await waitForServer(timers);

      expect(ctx.place, furtherAt);
    });
  });

  testHeld('a server that does not count on is believed in the same minutes', (timers) async {
    await ctx.watch();
    await watchUpTo(leftAt);
    notes.isOff = true;
    await ctx.wait(stallLimit);
    ctx.now = ctx.now.add(const Duration(minutes: 7));
    notes
      ..isOff = false
      ..goOn('e1', furtherAt);

    await waitForServer(timers);

    expect(ctx.place, furtherAt);
  });

  group('a device that was in it before and is ended late', () {
    const gotTo = Duration(minutes: 11);

    /// Somebody turns to this one, and gets further here.
    Future<void> goOn() async {
      notes.note('e1', leftAt);
      await ctx.watch(place: gotTo);
      await watchUpTo(gotTo);
      expect(notes.at('e1'), (11, false));
    }

    test('does not take back what is paused here', () async {
      await goOn();
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      await ctx.wait(_moment);

      notes.goOn('e1', leftAt);
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      await ctx.wait(_moment);

      expect((ctx.place, notes.at('e1')), (gotTo, (11, false)));
    });

    test('does not take back what had followed that one before', () async {
      await ctx.watch(place: const Duration(minutes: 3));
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      notes.note('e1', leftAt);
      await ctx.wait(const Duration(minutes: 5));
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      expect(ctx.place, leftAt);
      await ctx.sut.unpause();
      for (var place = leftAt; place <= gotTo; place += const Duration(seconds: 1)) {
        ctx.player.current.position = place;
        await ctx.wait(const Duration(seconds: 1));
      }
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      await ctx.wait(_moment);

      notes.goOn('e1', leftAt);
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();
      await ctx.wait(_moment);

      expect((ctx.place, notes.at('e1')), (gotTo, (11, false)));
    });

    test('does not take back what waited while the TV was off', () async {
      await goOn();
      await ctx.turnOff();
      notes.goOn('e1', leftAt);

      await turnOnAfter(const Duration(hours: 2));
      await ctx.wait(_moment);

      expect((ctx.place, notes.at('e1')), (gotTo, (11, false)));
    });

    test('does not take back what comes back after the device has ended the app', () async {
      await goOn();

      final next = await startAgain(meanwhile: () => notes.goOn('e1', leftAt));

      expect((next.playing, next.place), ('e1', gotTo));
    });

    test('does not keep this one from telling its place while the server still waits for it', () async {
      final now = DateTime.utc(2026);
      notes
        ..own = {...notes.own, 'LastActivityDate': now.toIso8601String()}
        ..others = [
          {...elsewhere(), 'LastPlaybackCheckIn': now.subtract(const Duration(minutes: 3)).toIso8601String()},
        ];
      await goOn();
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      ctx.server.requests.clear();

      await ctx.wait(_moment);
      await ctx.wait(_moment);

      expect(ctx.told('/Progress'), isNotEmpty);
    });
  });

  group('a server that hangs', () {
    /// The next report is on its way until what this returns has an answer.
    Future<Completer<Object?>> hang({Duration place = leftAt}) async {
      ctx.player.current.position = place + const Duration(seconds: 1);
      final answer = Completer<Object?>();
      final hear = ctx.server.answers['POST /Sessions/Playing/Progress'];
      ctx.server.answers['POST /Sessions/Playing/Progress'] = answer;
      await ctx.wait(_moment);
      ctx.server.answers['POST /Sessions/Playing/Progress'] = hear;
      return answer;
    }

    test('still hears that what was passed over is seen', () async {
      // Nothing comes after it.
      await ctx.watch(id: 'e3');
      ctx.sut.hearOfElsewhere(marked('e3'));
      final answer = await hang(place: const Duration(minutes: 17));

      final finished = ctx.playback.finish();
      await pumpEventQueue();
      ctx.now = ctx.now.add(const Duration(seconds: 20));
      answer.complete(null);
      await finished;
      await pumpEventQueue();

      expect(notes.at('e3'), (0, true));
    });

    test('hears no old place once the device wakes', () async {
      await ctx.watch();
      await watchUpTo(leftAt);
      final answer = await hang();
      ctx.player.current.position = leftAt + _moment;
      await ctx.wait(_moment);
      unawaited(ctx.sut.suspend());
      await pumpEventQueue();
      notes.note('e1', furtherAt);
      ctx.now = ctx.now.add(const Duration(hours: 2));

      answer.completeError(const ServerUnreachable('off'));
      await pumpEventQueue();

      expect(notes.at('e1'), (14, false));
    });

    testHeld('is not waited for before a video goes on after an outage', (timers) async {
      await ctx.watch();
      await watchUpTo(leftAt);
      await hang();
      notes.isOff = true;
      await ctx.wait(stallLimit);
      expect(ctx.on, PlaybackPhase.failed);
      notes.isOff = false;

      await ctx.wait(_moment);
      await timers.elapse(lastReportLimit * 2);
      await ctx.wait(outageCheckInterval);

      expect(ctx.on, PlaybackPhase.playing);
    });
  });

  group('after an outage, where the same person has gone on elsewhere,', () {
    const cut = Duration(minutes: 12);

    Future<void> pass(HeldTimers timers, Duration time) async {
      for (var i = 0; i < time.inSeconds; i++) {
        await ctx.wait(const Duration(seconds: 1));
        await timers.elapse(const Duration(seconds: 1));
      }
    }

    Future<void> lose(HeldTimers timers, {Duration away = const Duration(minutes: 1)}) async {
      await ctx.watch(place: cut);
      await watchUpTo(cut);
      notes.isOff = true;
      await ctx.wait(stallLimit);
      expect(ctx.on, PlaybackPhase.failed);
      await pass(timers, away);
      notes.isOff = false;
    }

    for (final (how, hears) in [('by itself', false), ('from the server', true)]) {
      testHeld('it does not play on while they are there, when it finds that out $how', (timers) async {
        await lose(timers);
        notes
          ..note('e1', const Duration(minutes: 13))
          ..others = [elsewhere()];
        hears ? ctx.sut.hearOfElsewhere(const LibraryChange.anything()) : null;

        await pass(timers, const Duration(seconds: 20));

        // Its picture is back, and says nothing of its place to the server.
        expect((ctx.on, ctx.place), (PlaybackPhase.paused, const Duration(minutes: 13)));
        expect(ctx.playback.isAside, isTrue);
      });
    }

    for (final away in const [Duration(seconds: 3), Duration(minutes: 1), Duration(minutes: 7)]) {
      testHeld('it plays on where it only waits elsewhere since an hour, after ${away.inSeconds} seconds', (
        timers,
      ) async {
        final since = ctx.now.subtract(const Duration(hours: 1));
        notes.others = [elsewhere(isPaused: true, pausedAt: since)];
        await lose(timers, away: away);
        // The server knows of nothing here any more, such as after it was started again.
        ctx.server.answers['GET /Sessions'] = () => [notes.own, ...notes.others];

        await pass(timers, const Duration(seconds: 30));

        expect((ctx.on, ctx.playback.isPaused.value), (PlaybackPhase.playing, false));
      });
    }

    testHeld('it plays on where only the answer to its last report was lost', (timers) async {
      await ctx.watch(place: cut);
      await watchUpTo(cut);
      notes.isOff = true;
      ctx.player.current.position = cut + const Duration(seconds: 40);
      await ctx.wait(const Duration(seconds: 2));
      await ctx.wait(stallLimit);
      expect(ctx.on, PlaybackPhase.failed);
      notes
        ..isOff = false
        ..goOn('e1', ctx.place);

      await pass(timers, const Duration(seconds: 30));

      expect((ctx.on, ctx.playback.isPaused.value), (PlaybackPhase.playing, false));
    });

    testHeld('Play finds out where somebody has only gone on elsewhere since', (timers) async {
      await lose(timers, away: outageLimit);
      await pass(timers, const Duration(seconds: 30));
      // The server says so to nobody.
      notes.goOn('e1', const Duration(minutes: 15));
      await pass(timers, const Duration(minutes: 1));
      expect(ctx.place, cut);

      unawaited(ctx.sut.unpause());
      await pass(timers, const Duration(seconds: 3));

      expect((ctx.on, ctx.place), (PlaybackPhase.playing, const Duration(minutes: 15)));
    });

    testHeld('it waits at the newest place once they have stopped there', (timers) async {
      await lose(timers);
      notes
        ..note('e1', const Duration(minutes: 13))
        ..others = [elsewhere()];
      await pass(timers, const Duration(seconds: 20));
      notes
        ..goOn('e1', furtherAt)
        ..others = const [];
      ctx.sut.hearOfElsewhere(marked('e1'));

      await pass(timers, const Duration(seconds: 20));

      expect((ctx.on, ctx.place), (PlaybackPhase.paused, furtherAt));
    });

    testHeld('it plays for whoever asks for it here', (timers) async {
      await lose(timers);
      notes
        ..note('e1', furtherAt)
        ..others = [elsewhere(isPaused: true)];

      unawaited(ctx.sut.retry());
      await pass(timers, const Duration(seconds: 3));

      expect((ctx.on, ctx.place), (PlaybackPhase.playing, furtherAt));
    });

    for (final away in const [Duration(minutes: 1), Duration(minutes: 11)]) {
      testHeld('it is over once they have seen the rest, after ${away.inMinutes} minutes', (timers) async {
        await lose(timers, away: away);
        notes
          ..note('e1', const Duration(minutes: 14))
          ..others = [elsewhere()];
        ctx.sut.hearOfElsewhere(const LibraryChange.anything());
        await pass(timers, const Duration(seconds: 30));
        notes
          ..goOn('e1', lengthElsewhere)
          ..others = const [];
        ctx.sut.hearOfElsewhere(marked('e1'));

        await pass(timers, const Duration(seconds: 30));

        expect((ctx.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
      });
    }

    testHeld('the server does not wait for this device any more once it is over', (timers) async {
      await lose(timers);
      notes.finish('e1');
      ctx.server.requests.clear();

      await pass(timers, const Duration(seconds: 20));

      expect(ctx.phase, QueuePhase.idle);
      // Otherwise it would note the old place a few minutes later.
      expect(ctx.told('/Stopped').map((stop) => (stop['Failed'], stop['PositionTicks'])), [(true, null)]);
    });
  });

  for (final away in const [Duration(seconds: 10), Duration(seconds: 30), Duration(minutes: 1)]) {
    test('what could not be opened goes on by itself after an outage of ${away.inSeconds} seconds', () async {
      notes.isOff = true;
      await ctx.sut.play(BaseItemDto(newItem('e1')));
      expect(ctx.phase, QueuePhase.failed);
      for (var i = 0; i < away.inSeconds; i++) {
        await ctx.wait(const Duration(seconds: 1));
      }
      notes.isOff = false;

      for (var i = 0; i < outageCheckInterval.inSeconds + 1; i++) {
        await ctx.wait(const Duration(seconds: 1));
      }

      expect(ctx.phase, QueuePhase.open);
    });
  }

  group('whoever was away for a few seconds', () {
    test('sees the picture at once', () async {
      await ctx.leave();
      notes.held = Completer();

      final shown = turnOnAfter(const Duration(seconds: 3));
      await pumpEventQueue();

      expect(ctx.server.to('/Items/e1/PlaybackInfo'), hasLength(1));
      await shown;
    });

    test('hears their book at once', () async {
      final book = {...newItem('e1', type: 'AudioBook'), 'MediaType': 'Audio'};
      ctx.server.answers['GET /Items/e1'] = book;
      await ctx.sut.playAll([BaseItemDto(book)]);
      await ctx.playUpTo(const Duration(seconds: 1));
      await watchUpTo(leftAt);
      await ctx.turnOff();
      notes.held = Completer();

      ctx
        ..now = ctx.now.add(const Duration(seconds: 3))
        ..sut.resume();
      await pumpEventQueue();

      expect(ctx.on, PlaybackPhase.playing);
    });
  });

  group('the own stop, heard while the same title opens again,', () {
    Future<void> open({required Duration left, required Future<void> Function() again}) async {
      await ctx.watch();
      await watchUpTo(left);
      await ctx.sut.stop();
      await pumpEventQueue();
      final item = Completer<Object?>();
      final answer = ctx.server.answers['GET /Items/e1'];
      ctx.server.answers['GET /Items/e1'] = item;
      final opened = again();
      await pumpEventQueue();
      ctx.sut.hearOfElsewhere(marked('e1'));
      ctx.server.answers['GET /Items/e1'] = answer;
      item.complete(notes.itemOf('e1'));
      await opened;
      await pumpEventQueue();
    }

    test('does not end it', () async {
      await open(left: _credits, again: () => ctx.sut.play(BaseItemDto(newItem('e1'))));

      expect((ctx.phase, ctx.playing), (QueuePhase.open, 'e1'));
    });

    test('does not take it back to where it was left', () async {
      await open(left: leftAt, again: () => ctx.sut.play(BaseItemDto(newItem('e1'))));

      expect((ctx.phase, ctx.place), (QueuePhase.open, Duration.zero));
    });
  });

  /// The clock of the apps stands still while nothing is on.
  group('what is on again after a break, where the server is slow,', () {
    Future<void> playAgain({required Duration left, Duration from = Duration.zero}) async {
      await ctx.watch();
      final kept = BaseItemDto(notes.itemOf('e1'));
      await watchUpTo(left);
      await ctx.sut.stop();
      await pumpEventQueue();
      ctx.now = ctx.now.add(const Duration(minutes: 1));
      final item = Completer<Object?>();
      final answer = ctx.server.answers['GET /Items/e1'];
      ctx.server.answers['GET /Items/e1'] = item;

      final opened = ctx.sut.play(kept, from: from);
      await ctx.wait(const Duration(milliseconds: 500));
      ctx.server.answers['GET /Items/e1'] = answer;
      item.complete(notes.itemOf('e1'));
      await opened;
      await pumpEventQueue();
    }

    test('opens also when it was seen to its end before', () async {
      await playAgain(left: _credits);

      expect((ctx.phase, ctx.playing), (QueuePhase.open, 'e1'));
    });

    test('begins where somebody wants it to', () async {
      await playAgain(left: leftAt, from: const Duration(minutes: 2));

      expect((ctx.phase, ctx.place), (QueuePhase.open, const Duration(minutes: 2)));
    });
  });

  test('a TV that is on again asks only once', () async {
    await ctx.leave();
    notes.held = Completer();
    ctx
      ..now = ctx.now.add(const Duration(hours: 2))
      ..sut.resume();
    final shown = ctx.sut.showAgain();
    await ctx.wait(const Duration(milliseconds: 500));
    notes.held!.complete();
    await shown;
    await pumpEventQueue();

    expect(ctx.server.to('/UserItems/e1/UserData'), hasLength(1));
  });

  group('one press on Play', () {
    test('asks only once about what an outage cut off', () async {
      await ctx.watch();
      await watchUpTo(leftAt);
      notes.isOff = true;
      await ctx.wait(stallLimit);
      notes.isOff = false;
      ctx.server.answers['GET /UserItems/e1/UserData'] = const ServerUnreachable('no route');
      ctx.server.requests.clear();

      await ctx.sut.unpause();
      await pumpEventQueue();

      expect(ctx.on, PlaybackPhase.playing);
      expect(ctx.server.to('/UserItems/e1/UserData'), hasLength(1));
    });

    testHeld('waits only once for the next episode', (timers) async {
      await ctx.watch();
      await ctx.finishItem();
      expect(ctx.phase, QueuePhase.upNext);
      await ctx.turnOff();
      notes.held = Completer();
      ctx
        ..now = ctx.now.add(const Duration(hours: 2))
        ..sut.resume();

      unawaited(ctx.sut.unpause());
      await timers.elapse(elsewhereLimit);
      await pumpEventQueue();

      expect((ctx.phase, ctx.playing), (QueuePhase.open, 'e2'));
    });
  });

  group('an app that the device has ended', () {
    test('tells the place of what the server had heard of no more than its beginning', () async {
      await ctx.watch(place: const Duration(seconds: 40));
      await watchUpTo(const Duration(seconds: 40));
      notes.isOff = true;
      await ctx.playUpTo(const Duration(minutes: 6));
      await ctx.sut.pause();

      final next = await startAgain(meanwhile: () => notes.isOff = false);
      await next.wait(_moment);
      await next.wait(_moment);

      expect((next.place, notes.at('e1')), (const Duration(minutes: 6), (6, false)));
    });

    test('tells nothing of what somebody had taken out of what to go on with before', () async {
      await ctx.watch();
      await ctx.sut.pause();
      await ctx.wait(const Duration(seconds: 2));
      await ctx.wait(_moment);
      notes.forget('e1');
      ctx.sut.hearOfElsewhere(marked('e1'));
      await pumpEventQueue();

      final next = await startAgain();
      for (var i = 0; i < 3; i++) {
        await next.wait(_moment);
      }

      expect((next.place, notes.at('e1')), (leftAt, (0, false)));
    });

    test('goes on from here where the server had heard of no place since it was opened', () async {
      notes.note('e1', const Duration(minutes: 5));
      await ctx.sut.playAll([await ctx.library.getItem('e1')]);
      await ctx.playUpTo(const Duration(seconds: 1));
      notes.isOff = true;
      await ctx.wait(_moment);
      await ctx.playUpTo(const Duration(minutes: 7));

      final next = await startAgain(meanwhile: () => notes.isOff = false);

      expect((next.playing, next.place), ('e1', const Duration(minutes: 7)));
    });

    group('and that comes back without an answer', () {
      Future<TestContext> startUnanswered({void Function()? meanwhile}) => startAgain(
        meanwhile: meanwhile,
        prepare: (next) => next.server.answers['GET /UserItems/e1/UserData'] = const ServerUnreachable('off'),
      );

      test('waits where it was', () async {
        await ctx.watch();

        final next = await startUnanswered();

        expect((next.playing, next.place), ('e1', leftAt));
      });

      test('asks again before it tells its place', () async {
        await ctx.watch();

        final next = await startUnanswered(meanwhile: () => notes.finish('e1'));
        next.server.answers['GET /UserItems/e1/UserData'] = ctx.server.answers['GET /UserItems/e1/UserData'];
        for (var i = 0; i < 3; i++) {
          await next.wait(_moment);
        }

        expect((next.phase, notes.at('e1')), (QueuePhase.idle, (0, true)));
      });
    });

    test('had kept what the server heard of the end', () async {
      await ctx.watch();
      await watchUpTo(leftAt);
      await ctx.playUpTo(const Duration(minutes: 9));
      final store = MemoryStore();
      final comeback = Comeback(store: store, accountId: 'p', player: ctx.sut, logger: ctx.logger);
      unawaited(ctx.sut.suspend());
      await comeback.leave();

      expect(store.read('left_halfway'), contains('"told":${const Duration(minutes: 9).inMilliseconds}'));
    });
  });

  test('a song that is paused is told again after a report has failed', () async {
    final song = {...newItem('e1', type: 'Audio'), 'RunTimeTicks': const Duration(hours: 1).inTicks};
    ctx.server.answers['GET /Items/e1'] = song;
    await ctx.sut.playAll([BaseItemDto(song)]);
    await ctx.playUpTo(const Duration(seconds: 1));
    await ctx.sut.pause();
    notes.isOff = true;
    await ctx.wait(_moment);
    notes.isOff = false;
    ctx.server.requests.clear();

    for (var i = 0; i < 4; i++) {
      await ctx.wait(_moment);
    }

    expect(ctx.told('/Progress'), hasLength(greaterThan(2)));
  });

  test('a computer that slept asks before it tells its old place', () async {
    await ctx.watch();
    await ctx.sut.pause();
    await ctx.wait(const Duration(seconds: 2));
    await ctx.wait(_moment);
    notes.note('e1', furtherAt);

    await ctx.wait(const Duration(hours: 2));

    expect((ctx.place, notes.at('e1')), (furtherAt, (14, false)));
  });
}
