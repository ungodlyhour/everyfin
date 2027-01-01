import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:jellyfin_api/jellyfin_api.dart';
import 'package:test/test.dart';

import 'adapters.dart';
import 'fake_line.dart';
import 'fake_time.dart';
import 'fakes.dart';
import 'queue_player_test.dart' as queue;

const _about = 'GET /everyfin/api/about';
const _me = 'GET /everyfin/api/limits/1/me';
const _refused = {'MediaSources': <Object>[], 'ErrorCode': 'NotAllowed'};

Object? _example(String name) => jsonDecode(readFile('../../plugin/examples/$name.json'));

Map<String, Object?> _left(Duration left, {String state = 'on'}) => {
  ..._example('limits/me')! as Map<String, Object?>,
  'state': state,
  'left': left.inSeconds,
};

/// Playing goes through the real queue player, with a player that pretends.
class _Context {
  _Context({String kept = 'with-a-limit', this.time}) {
    server.answers.addAll({
      _about: _example('about/$kept'),
      _me: _example('limits/me'),
      'GET /Users/Me': {'Id': 'u1'},
    });
    final client = server.client();
    final events = line.events(client);
    plugin = ServerPlugin(
      client: client,
      events: events,
      store: MemoryStore({'p/plugin': readFile('../../plugin/examples/about/$kept.json')}),
      accountId: 'p',
      isKnown: () => true,
      logger: playing.logger,
    );
    sut = WatchTime(
      client: client,
      plugin: plugin,
      events: events,
      player: player,
      isOver: () => isOver,
      now: () => time?.now() ?? playing.now,
      logger: playing.logger,
    );
  }

  final FakeTime? time;
  final playing = queue.TestContext();
  final line = FakeLine();
  late final ServerPlugin plugin;
  late final WatchTime sut;
  bool isOver = false;

  FakeServer get server => playing.server;
  QueuePlayer get player => playing.sut;
  int get asked => server.to('/everyfin/api/limits/1/me').length;
  Duration? get left => sut.today.value?.left;

  Future<void> _settle() => time?.pass(Duration.zero) ?? pumpEventQueue();

  Future<void> start() async {
    sut.start();
    await _settle();
  }

  Future<void> play([String id = 'e1', Duration from = Duration.zero]) async {
    final playing = player.play(BaseItemDto(queue.newItem(id)), from: from);
    await _settle();
    await playing;
  }
}

void main() {
  group('what the server says', () {
    test('is read from the examples of the plugin', () {
      final on = TimeToday.read(_example('limits/me'))!;
      final finishing = TimeToday.read(_example('limits/me-finishing'))!;
      final over = TimeToday.read(_example('limits/me-over'))!;

      expect((on.state, on.isOver, on.whole.inMinutes, on.left.inMinutes), (TimeState.on, false, 120, 48));
      expect(on.next, DateTime.utc(2026, 12, 28, 3));
      expect((finishing.state, finishing.isOver), (TimeState.finishing, true));
      expect((over.state, over.isOver, over.left), (TimeState.over, true, Duration.zero));
      expect(TimeToday.read(_example('limits/me-off')), isNull);
    });

    for (final (what, said) in [
      ('nothing', null),
      ('a state of a later plugin', {'state': 'asleep', 'minutes': 120, 'left': 60}),
      ('no number', {'state': 'on', 'minutes': 'many', 'left': 60}),
    ]) {
      test('means no limit when it is $what', () => expect(TimeToday.read(said), isNull));
    }

    test('may leave out when there is more', () {
      expect(TimeToday.read({'state': 'over', 'minutes': 0, 'left': 0, 'next': null})?.next, isNull);
    });

    test('is as good as no limit when it is all of the day', () {
      bool isWholeDay(int minutes) => TimeToday.read({'state': 'on', 'minutes': minutes, 'left': 60})!.isWholeDay;

      expect((isWholeDay(1440), isWholeDay(1439)), (true, false));
    });
  });

  group('asks', () {
    test('nothing for somebody without a limit, whatever they do', () async {
      final ctx = _Context(kept: 'with-limits-for-others');
      await ctx.start();
      ctx.line.open();
      await pumpEventQueue();
      await ctx.play();
      await ctx.player.stop();
      await pumpEventQueue();

      expect((ctx.sut.isLimited, ctx.asked, ctx.sut.today.value), (false, 0, null));
    });

    test('once everything else is there, and again after each video and each cut', () async {
      final ctx = _Context();
      ctx.line.open();
      await pumpEventQueue();
      expect((ctx.sut.isLimited, ctx.asked), (true, 0));

      await ctx.start();
      expect((ctx.asked, ctx.left), (1, const Duration(minutes: 48)));

      await ctx.play();
      expect(ctx.asked, 1);

      ctx.server.answers[_me] = _left(const Duration(minutes: 30));
      await ctx.player.stop();
      await pumpEventQueue();
      expect((ctx.asked, ctx.left), (2, const Duration(minutes: 30)));

      ctx.line.drop();
      await pumpEventQueue();
      ctx.line.open();
      await pumpEventQueue();
      expect(ctx.asked, 3);
    });

    test('nothing more once somebody else is there', () async {
      final ctx = _Context();
      await ctx.start();
      await ctx.play();

      ctx.isOver = true;
      await ctx.player.close();
      await pumpEventQueue();

      expect(ctx.asked, 1);
    });

    test('what the plugin does now when a limit was lifted or it has gone', () async {
      for (final answer in [_example('limits/me-off'), 404]) {
        final ctx = _Context();
        ctx.server.answers.addAll({_me: answer, _about: _example('about/without-features')});
        await ctx.start();

        expect((ctx.sut.isLimited, ctx.sut.today.value), (false, null));
      }
    });

    test('and is told of the first limit', () async {
      final ctx = _Context(kept: 'without-features');
      await ctx.start();
      ctx.server.answers[_about] = _example('about/with-a-limit');

      expect(await ctx.sut.hear(), TimeNews.little);
      await pumpEventQueue();

      expect((ctx.sut.isLimited, ctx.left), (true, const Duration(minutes: 48)));
    });

    test('and an old answer does not take the place of a newer one', () async {
      final ctx = _Context();
      final slow = Completer<Object?>();
      ctx.server.answers[_me] = Sequence([slow, _left(const Duration(minutes: 5))]);
      final first = ctx.sut.ask();
      await ctx.sut.ask();
      slow.complete(_left(const Duration(minutes: 50)));
      await first;

      expect(ctx.left, const Duration(minutes: 5));
    });

    test('an incomplete answer from an older plugin cannot lift a limit', () async {
      final ctx = _Context();
      await ctx.start();
      ctx.server.answers[_me] = {'state': 'on'};

      expect(await ctx.sut.ask(), isNull);
      expect((ctx.sut.isLimited, ctx.left), (true, const Duration(minutes: 48)));
    });

    test('and keeps what it knew when nobody answers', () async {
      final ctx = _Context();
      await ctx.start();
      ctx.server.answers[_me] = const ServerUnreachable('away');

      expect(await ctx.sut.ask(), isNull);
      expect(await ctx.sut.hear(), isNull);
      expect(ctx.left, const Duration(minutes: 48));
    });
  });

  test('counts along with the screen off', () async {
    final time = FakeTime();
    await time.run(() async {
      final ctx = _Context(time: time);
      await ctx.start();
      await ctx.play();
      ctx.player.hidePicture(PictureHiding.unseen);

      await time.pass(const Duration(seconds: 25));

      expect(ctx.left, const Duration(seconds: 2860));
    });
  });

  test('counts along while a video plays, and not during a pause', () async {
    final time = FakeTime();
    await time.run(() async {
      final ctx = _Context(time: time);
      await ctx.start();
      await ctx.play();
      final seen = <int>[];
      ctx.sut.today.listen((today) => seen.add(today!.left.inSeconds));
      await time.pass(const Duration(seconds: 25));
      expect(seen, [2870, 2860]);

      await ctx.player.pause();
      await time.pass(const Duration(minutes: 5));
      expect(ctx.left, const Duration(seconds: 2855));

      await ctx.player.unpause();
      await time.pass(const Duration(hours: 2));
      expect((ctx.left, ctx.sut.today.value?.state), (Duration.zero, TimeState.on));

      ctx.server.answers[_me] = _example('limits/me-over');
      await ctx.player.stop();
      await time.pass(Duration.zero);
      expect(time.repeating, 0);
    });
  });

  group('news', () {
    for (final (what, before, now, news) in [
      ('little is left', _left(const Duration(minutes: 12)), _left(const Duration(minutes: 10)), TimeNews.little),
      ('somebody gave more', _left(const Duration(minutes: 5)), _left(const Duration(minutes: 20)), TimeNews.more),
      ('there is more again', _example('limits/me-over'), _left(const Duration(minutes: 1)), TimeNews.more),
      ('it is over', _left(const Duration(minutes: 1)), _example('limits/me-over'), TimeNews.over),
      (
        'the episode may finish',
        _left(const Duration(minutes: 1)),
        _example('limits/me-finishing'),
        TimeNews.finishing,
      ),
      ('that is known', _example('limits/me-finishing'), _example('limits/me-finishing'), TimeNews.none),
      ('there is no limit any more', _left(const Duration(minutes: 1)), _example('limits/me-off'), TimeNews.none),
    ]) {
      test('is told apart when $what', () async {
        final ctx = _Context();
        ctx.server.answers[_me] = Sequence([before, now]);
        await ctx.start();

        expect(await ctx.sut.hear(), news);
      });
    }
  });

  group('when the time is over', () {
    test('what plays is held back, and goes on from its place once there is more', () async {
      final ctx = _Context();
      await ctx.start();
      await ctx.play();
      await ctx.playing.playUpTo(const Duration(minutes: 7));
      ctx.server.answers[_me] = _example('limits/me-over');

      expect(await ctx.sut.isWhyToStop(), isTrue);
      await ctx.player.holdBack();
      await pumpEventQueue();

      expect((ctx.playing.phase, ctx.player.state.value.item?.id), (QueuePhase.failed, 'e1'));
      expect(ctx.player.state.value.failure, isA<TimeIsOver>());
      expect(ctx.player.lastPlayed.value?.position, const Duration(minutes: 7));
      expect((ctx.player.waitsForTime?.item.id, ctx.player.waitsForTime?.isLeftHalfway), ('e1', true));
      final stopped = ctx.server.to('/Sessions/Playing/Stopped').single.body! as Map<String, Object?>;
      expect(stopped['PositionTicks'], const Duration(minutes: 7).inTicks);

      ctx.server.answers[_me] = _left(const Duration(minutes: 15));
      await ctx.sut.ask();
      await ctx.player.unpause();
      await pumpEventQueue();

      expect((ctx.playing.phase, ctx.playing.playing), (QueuePhase.open, 'e1'));
      expect(ctx.player.waitsForTime, isNull);
      expect(ctx.playing.player.sessions, hasLength(2));
      expect(ctx.player.playback.position.value, const Duration(minutes: 7));
    });

    test('leaving what is held back keeps where it was', () async {
      final ctx = _Context();
      await ctx.play();
      await ctx.playing.playUpTo(const Duration(minutes: 7));
      await ctx.player.holdBack();
      await ctx.player.stop();

      expect(ctx.player.isIdle, isTrue);
      expect(ctx.player.lastPlayed.value?.position, const Duration(minutes: 7));
    });

    test('nothing that is not on is held back', () async {
      final ctx = _Context();
      await ctx.player.holdBack();

      expect(ctx.player.isIdle, isTrue);
      expect(await ctx.sut.isWhyToStop(), isFalse);
      expect(ctx.asked, 0);
    });

    test('that is why something is refused', () async {
      final ctx = _Context();
      await ctx.start();
      ctx.server.answers.addAll({'POST /Items/e1/PlaybackInfo': _refused, _me: Completer<Object?>()});
      await ctx.play();
      expect((ctx.player.hasFailed, ctx.sut.today.value?.isOver), (true, true));
      expect(ctx.player.state.value.failure, isNull);
      expect((ctx.player.waitsForTime?.item.id, ctx.player.waitsForTime?.isLeftHalfway), ('e1', false));

      (ctx.server.answers[_me]! as Completer<Object?>).complete(_example('limits/me-over'));
      await pumpEventQueue();
      expect(ctx.player.state.value.failure, isA<TimeIsOver>());
      expect(ctx.sut.today.value?.next, isNotNull);

      ctx.server.answers['POST /Items/e1/PlaybackInfo'] = {
        'PlaySessionId': 'e1',
        'MediaSources': queue.newItem('e1')['MediaSources'],
      };
      await ctx.player.unpause();
      expect(ctx.playing.playing, 'e1');
      expect(ctx.player.hasFailed, isFalse);
    });

    test('and with some left, or without a limit, it is for another reason', () async {
      for (final kept in ['with-a-limit', 'without-features']) {
        final ctx = _Context(kept: kept);
        await ctx.start();
        ctx.server.answers['POST /Items/e1/PlaybackInfo'] = _refused;
        await ctx.play();

        expect((ctx.player.hasFailed, ctx.player.state.value.failure), (true, null));
        expect(ctx.player.playback.state.value.problem, PlaybackProblem.notAllowed);
        expect(ctx.sut.today.value?.isOver ?? false, isFalse);
        expect(ctx.player.waitsForTime, isNull);
      }
    });

    test('the next episode neither comes by itself nor is offered', () async {
      final ctx = _Context();
      ctx.server.answers[_me] = _example('limits/me-finishing');
      await ctx.start();
      await ctx.play();
      await ctx.playing.playUpTo(const Duration(minutes: 19, seconds: 50));
      expect(ctx.player.offer.value, isNull);

      await ctx.playing.finishItem();
      expect((ctx.playing.phase, ctx.player.state.value.secondsLeft), (QueuePhase.upNext, null));
      expect(ctx.player.waitsForTime?.item.id, 'e2');

      await ctx.playing.wait(const Duration(minutes: 5));
      expect(ctx.playing.phase, QueuePhase.upNext);
    });

    test('and it plays at once when there is more, although it was refused until then', () async {
      final ctx = _Context();
      final next = queue.newItem('e2');
      next['MediaSources'] = [
        {
          ...(next['MediaSources']! as List<Object?>).single! as Map<String, Object?>,
          'Protocol': 'File',
          'MediaStreams': [
            {'Type': 'Video', 'Index': 0, 'Codec': 'h264'},
          ],
        },
      ];
      ctx.server.answers.addAll({
        _me: _example('limits/me-finishing'),
        'GET /Items/e2': next,
        'POST /Items/e2/PlaybackInfo': _refused,
      });
      await ctx.start();
      await ctx.play();
      await ctx.playing.playUpTo(const Duration(minutes: 19, seconds: 50));
      await ctx.playing.finishItem();

      ctx.server.answers.addAll({
        _me: _left(const Duration(minutes: 15)),
        'POST /Items/e2/PlaybackInfo': {'PlaySessionId': 'e2', 'MediaSources': next['MediaSources']},
      });
      await ctx.sut.ask();
      await ctx.player.next();
      await pumpEventQueue();

      expect((ctx.playing.phase, ctx.playing.playing, ctx.player.hasFailed), (QueuePhase.open, 'e2', false));
    });
  });
}
