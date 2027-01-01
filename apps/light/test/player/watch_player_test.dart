import 'package:core/core.dart';
import 'package:light/src/player/av_player.dart';
import 'package:test/test.dart';

import '../../../../packages/core/test/fakes.dart' show HeldTimers;
import 'av_core_test.dart' show Film;
import 'fake_av_play.dart';

class _BusyTv extends FakeAvPlay {
  @override
  void stop() {
    if (pending != null) throw 'Busy';
    super.stop();
  }

  @override
  void close() {
    if (pending != null) throw 'Busy';
    super.close();
  }
}

const minute = Duration(minutes: 1);
final first = Uri.parse('https://test.invalid/first');
final second = first.resolve('second');
final fails = throwsA(isA<PlayerException>());

void main() {
  for (final success in [true, false]) {
    test(
      'Leaving during a jump closes the first film before the next, even on a ${success ? "success" : "refusal"}',
      () async {
        final tv = _BusyTv();
        final player = AvPlayer(tv);
        final old = await player.open(first);
        await old.prepare();
        await old.play();
        tv.hold = true;
        final interrupted = expectLater(old.seek(minute), fails);
        await pumpEventQueue();
        final answer = tv.pending!;
        await old.close();
        await interrupted;
        final next = player.open(second);
        await pumpEventQueue();
        expect(tv.invalid, isEmpty);
        expect(tv.state, State.playing);
        success ? answer.done() : answer.fail('refused');
        final current = await next;
        expect(tv.calls.where({'open', 'stop', 'close'}.contains), ['open', 'stop', 'close', 'open']);
        answer.done();
        expect(tv.state, State.idle);
        await current.close();
      },
    );
  }

  test('An unanswered jump limits the wait without handing a busy decoder to another film', () {
    final time = HeldTimers();
    return time.run(() async {
      final tv = _BusyTv();
      final player = AvPlayer(tv);
      final old = await player.open(first);
      await old.prepare();
      tv.hold = true;
      final interrupted = expectLater(old.seek(minute), fails);
      await pumpEventQueue();
      await old.close();
      await interrupted;
      final next = expectLater(player.open(second), fails);
      await time.elapse(seekLimit);
      await next;
      expect(tv.invalid, isEmpty);
      tv.pending!.done();
      expect(tv.state, State.none);
      await (await player.open(second)).close();
    });
  });

  test('A film abandoned while waiting for a jump never opens, even after the TV answers', () async {
    final tv = _BusyTv();
    final player = AvPlayer(tv);
    final old = await player.open(first);
    await old.prepare();
    tv.hold = true;
    final interrupted = expectLater(old.seek(minute), fails);
    await pumpEventQueue();
    final abandoned = expectLater(player.open(second), fails);
    await interrupted;
    player.rest();
    tv.pending!.done();
    await abandoned;
    expect(tv.urls, ['$first']);
    expect(tv.invalid, isEmpty);
    expect(tv.state, State.none);
  });

  test('Coming back during a jump waits for the first decoder to go, then restores the film paused', () async {
    final tv = _BusyTv();
    final player = AvPlayer(tv);
    final film = await player.open(first);
    await film.prepare();
    await film.play();
    tv.move(4000);
    tv.hold = true;
    final jump = film.seek(minute);
    await pumpEventQueue();
    player.setHidden(true);
    player.setHidden(false);
    await pumpEventQueue();
    expect(tv.urls, hasLength(1));
    tv.hold = false;
    tv.pending!.done();
    await jump;
    expect(tv.state, State.ready);
    expect(tv.time, 60000);
    expect(tv.invalid, isEmpty);
    await film.close();
  });

  for (final offset in [-1, 1, -4000]) {
    test('A resume ${offset}ms beside the mark plays the file once, from where it landed', () async {
      final film = Film();
      film.tv.landing = 60000 + offset;
      await film.playback.start(film.item, from: minute);
      expect(film.playback.state.value.phase, PlaybackPhase.playing);
      expect(film.tv.seeks, [60000]);
      expect(film.requests, hasLength(1));
      film.tv.move(61000 + offset);
      await film.playback.tick();
      expect(film.playback.position.value.inMilliseconds, 61000 + offset);
      await film.playback.stop();
    });
  }

  test('A late picture after a jump ahead lets core try the same place from the other side', () async {
    final film = Film();
    await film.playback.start(film.item);
    film.tv.move(5000);
    await film.playback.tick();
    film.tv
      ..hold = true
      ..landing = 65000;
    final jump = film.playback.seekTo(minute);
    await pumpEventQueue();
    film.tv.pending!.done();
    await pumpEventQueue();
    film.tv.landing = 59000;
    film.tv.pending!.done();
    await jump;
    await pumpEventQueue();
    expect(film.tv.seeks, [60000, 60000]);
    expect(film.requests, hasLength(1));
    await film.playback.stop();
  });

  test(
    'A place that the same picture is for leaves the film where it is, and anywhere else that is a refusal',
    () async {
      final film = Film();
      film.tv.landing = 65000;
      await film.playback.start(film.item, from: minute);
      await film.playback.seekTo(const Duration(seconds: 62), canEndLater: true);
      expect(film.tv.seeks, [60000, 62000]);
      expect(film.requests, hasLength(1));
      expect(film.playback.state.value.phase, PlaybackPhase.playing);

      await film.playback.seekTo(const Duration(seconds: 80), canEndLater: true);
      expect(film.requests, hasLength(2), reason: 'the server makes another stream of it');
      await film.playback.stop();
    },
  );

  test('A film that advances just a tenth of a second after resume gets the simpler version', () {
    final film = Film();
    return film.clock.run(() async {
      await film.playback.start(film.item, from: minute);
      film.tv.move(60100);
      await film.playback.tick();
      await film.clock.elapse(AvSession.firstMovementLimit);
      expect(film.requests, hasLength(2));
      expect(film.requests.last, containsPair('AllowVideoStreamCopy', false));
      await film.playback.stop();
    });
  });

  test('Even when the TV is already at the resume point it must play more than a tenth of a second', () {
    final time = HeldTimers();
    return time.run(() async {
      final tv = FakeAvPlay();
      final film = await AvPlayer(tv).open(first);
      tv.time = 60000;
      await film.prepare(start: minute);
      await film.play();
      tv.move(60100);
      await time.elapse(AvSession.firstMovementLimit);
      expect(tv.seeks, isEmpty);
      expect(tv.state, State.none);
      await film.close();
    });
  });

  test('A channel that freezes just beyond its starting picture gets the live wait and then closes', () {
    final time = HeldTimers();
    return time.run(() async {
      final tv = FakeAvPlay();
      final channel = await AvPlayer(tv).open(first, isGrowing: true);
      tv.time = 60000;
      await channel.prepare();
      final events = channel.events.toList();
      await channel.play();
      tv.move(60100);
      await time.elapse(AvSession.firstMovementLimit);
      expect(tv.state, State.playing);
      await time.elapse(growingWaitLimit - AvSession.firstMovementLimit);
      expect(tv.state, State.none);
      expect(((await events).single as PlayerFailed).reason, 'AVPlayNoProgress');
    });
  });
}
