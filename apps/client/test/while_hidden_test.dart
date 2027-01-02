import 'dart:async';

import 'package:client/constants.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/books/book_screen.dart';
import 'package:client/screens/home_shell.dart';
import 'package:client/screens/music/now_playing_screen.dart';
import 'package:client/screens/people_screen.dart';
import 'package:client/screens/player_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'episodes.dart';
import 'harness.dart';
import 'music_server.dart';

const _length = Duration(minutes: 5);
const _place = Duration(minutes: 2);

Map<String, Object?> _newTitle({required bool isMusic}) => {
  'Id': 'title',
  'Name': 'Night drive',
  'Type': isMusic ? 'Audio' : 'Movie',
  'MediaType': isMusic ? 'Audio' : 'Video',
  'RunTimeTicks': _length.inTicks,
  'MediaSources': [
    {
      'Id': 'title',
      'Container': 'mkv',
      'RunTimeTicks': _length.inTicks,
      'SupportsDirectPlay': true,
      'MediaStreams': [
        if (!isMusic) {'Type': 'Video', 'Index': 0, 'Codec': 'h264'},
        {'Type': 'Audio', 'Index': 1, 'Codec': 'aac'},
      ],
    },
  ],
};

/// Those who watch along.
class _Others implements PlaybackDirector {
  int pauses = 0;

  @override
  Future<void> pause() async => pauses++;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  for (final (goesOn, isMusic, plays) in [
    (WhileHidden.nothing, false, false),
    (WhileHidden.nothing, true, false),
    (WhileHidden.music, false, false),
    (WhileHidden.music, true, true),
    (WhileHidden.sound, false, true),
    (WhileHidden.sound, true, true),
    (WhileHidden.everything, false, true),
    (WhileHidden.everything, true, true),
  ]) {
    testWidgets('${isMusic ? 'a song' : 'a film'} ${plays ? 'plays on' : 'stops'} where ${goesOn.name} goes on', (
      tester,
    ) async {
      final title = _newTitle(isMusic: isMusic);
      final ctx = TestContext(tester, {
        'POST /Items/title/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': title['MediaSources']},
      });
      ctx.platform.whileHidden = goesOn;
      await ctx.start();
      await ctx.play(title);
      await ctx.settle();

      hideApp(tester);
      await ctx.settle();

      expect(ctx.session.player.playback.state.value.phase == PlaybackPhase.playing, plays);
      expect(ctx.socket.isOpen, plays);
      showApp(tester);
      await ctx.finish();
    });
  }

  group('with the screen off', () {
    Future<TestContext> watch(WidgetTester tester, {bool? isComingBack, FakeSleep? sleep, Size? phone}) async {
      final ctx = TestContext(tester, {
        ...newSeriesAnswers(),
        for (final episode in [1, 2])
          'POST /Items/e$episode/PlaybackInfo': {
            'PlaySessionId': 'p',
            'MediaSources': [
              {
                ...(newEpisode(episode)['MediaSources']! as List).single as Map<String, Object?>,
                'TranscodingUrl': '/videos/e$episode/master.m3u8',
              },
            ],
          },
      });
      ctx.platform
        ..isComingBack = isComingBack
        ..sleep = sleep
        ..smallWindow = FakeSmallWindow()
        ..whileHidden = WhileHidden.sound;
      await ctx.start(phone: phone);
      await ctx.play(newEpisode(1));
      await ctx.settle();
      return ctx;
    }

    /// What plays goes on for so many seconds.
    Future<void> playOn(WidgetTester tester, TestContext ctx, int seconds) async {
      for (var i = 0; i < seconds; i++) {
        ctx.platform.player.sessions.last.position += const Duration(seconds: 1);
        await tester.pump(const Duration(seconds: 1));
      }
    }

    PlaybackPhase phaseOf(TestContext ctx) => ctx.session.player.playback.state.value.phase;

    testWidgets('a video that waits out there is kept for the next start, also when the app had nearly given up', (
      tester,
    ) async {
      final sleep = FakeSleep();
      final ctx = await watch(tester, isComingBack: false, sleep: sleep);
      hideApp(tester);
      await playOn(tester, ctx, 5);
      await ctx.session.player.pause();
      await ctx.settle();

      final isAway = sleep.fallAsleep();
      await ctx.settle();
      await isAway;
      sleep.wakeUp();
      await ctx.settle();

      expect(ctx.platform.store.values, contains('left_halfway'));
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('a video is only heard, and has the same page with its picture for whoever looks again', (
      tester,
    ) async {
      final ctx = await watch(tester);
      final page = tester.state(find.byType(PlayerScreen));

      hideApp(tester);
      await ctx.settle();
      expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.playing, false));
      expect(find.byType(NowPlayingScreen, skipOffstage: false), findsNothing);

      showApp(tester);
      await tester.pump();
      expect(tester.state(find.byType(PlayerScreen)), page);
      await ctx.settle();
      expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.playing, true));
      expect(ctx.platform.player.sessions, hasLength(1));
      await ctx.finish();
    });

    testWidgets('a video stops for whoever wants that, and one that is paused is left as before', (tester) async {
      for (final isPaused in [false, true]) {
        final ctx = await watch(tester);
        ctx.services.preferences.isHeardUnseen.value = isPaused;
        if (isPaused) {
          await ctx.session.player.pause();
        }

        hideApp(tester);
        await ctx.settle();

        expect(phaseOf(ctx), isNot(PlaybackPhase.playing));
        expect(ctx.session.player.isPictureHidden, isFalse);
        expect(ctx.socket.isOpen, isFalse);
        showApp(tester);
        await ctx.finish();
      }
    });

    for (final (isFirst, order) in [(true, 'before'), (false, 'after')]) {
      testWidgets('nothing is heard of a video whose small window was closed right $order the app went', (
        tester,
      ) async {
        final ctx = await watch(tester);
        final window = ctx.platform.smallWindow!..goAway();
        await ctx.settle();

        if (isFirst) {
          window.isOn.value = false;
        }
        hideApp(tester);
        window.isOn.value = false;
        await ctx.settle();

        expect(phaseOf(ctx), isNot(PlaybackPhase.playing));
        expect(ctx.socket.isOpen, isFalse);
        showApp(tester);
        await ctx.settle();
        expect(find.byType(PlayerScreen), findsOneWidget);
        expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.paused, true));
        await ctx.finish();
      });
    }

    testWidgets('a video in the small window goes on as well, and after it had grown large again', (tester) async {
      final ctx = await watch(tester);
      final window = ctx.platform.smallWindow!..goAway();
      await ctx.settle();

      hideApp(tester);
      await ctx.settle();
      expect(phaseOf(ctx), PlaybackPhase.playing);

      showApp(tester);
      window.isOn.value = false;
      await ctx.settle(smallWindowAfterglow * 2);
      hideApp(tester);
      await ctx.settle();
      expect(phaseOf(ctx), PlaybackPhase.playing);
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('a small window that grows large for a PIN was not closed', (tester) async {
      final ctx = await watch(tester, phone: const Size(892, 412));
      final accounts = ctx.services.accounts;
      final watching = ctx.session.player.playback;
      await accounts.update(ctx.session.account, (known) => known.copyWith(pin: () => '1234', isPinAlwaysAsked: true));
      final window = ctx.platform.smallWindow!..goAway();
      await ctx.settle();
      hideApp(tester);
      await playOn(tester, ctx, 70);
      showApp(tester);
      await ctx.settle();
      expect((accounts.question.value, watching.state.value.phase), (WatcherQuestion.pin, PlaybackPhase.playing));

      window.isOn.value = false;
      await ctx.settle();
      expect(watching.state.value.phase, PlaybackPhase.playing);
      await accounts.activate(accounts.active.value);
      await ctx.settle();

      expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.playing, true));
      await ctx.finish();
    });

    testWidgets('those who watch along go on when the small window is closed here', (tester) async {
      final ctx = await watch(tester);
      final others = _Others();
      ctx.session.player.director = others;
      final window = ctx.platform.smallWindow!..goAway();
      await ctx.settle();

      hideApp(tester);
      window.isOn.value = false;
      await ctx.settle();

      expect((others.pauses, phaseOf(ctx)), (0, PlaybackPhase.paused));
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('a film that another device asks for meanwhile waits for somebody who looks', (tester) async {
      final ctx = await watch(tester);
      hideApp(tester);
      await ctx.settle();
      final before = ctx.platform.player.sessions.length;

      unawaited(ctx.session.player.play(BaseItemDto(newEpisode(2))));
      await ctx.settle();

      expect(phaseOf(ctx), isNot(PlaybackPhase.playing));
      expect(ctx.platform.player.sessions, hasLength(before));
      showApp(tester);
      await ctx.settle();
      expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.playing, true));
      await ctx.finish();
    });

    testWidgets('a film that was let go of after a long pause is not what headphones begin', (tester) async {
      final ctx = await watch(tester);
      ctx.platform.systemPlayer = FakeSystemPlayer();
      hideApp(tester);
      await ctx.settle();
      await ctx.session.player.pause();
      await tester.pump(unseenPauseLimit);
      await ctx.settle();
      expect(ctx.socket.isOpen, isFalse);
      final before = ctx.platform.player.sessions.length;
      unawaited(ctx.session.goOn());
      await ctx.settle();

      expect(ctx.platform.player.sessions, hasLength(before));
      expect(phaseOf(ctx), isNot(PlaybackPhase.playing));
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('one that was paused out there is on the disk, and no more once it goes on', (tester) async {
      final ctx = await watch(tester, isComingBack: false);
      hideApp(tester);
      await ctx.settle();
      expect(ctx.platform.store.values, isNot(contains('left_halfway')));

      await ctx.session.player.pause();
      await ctx.settle();
      expect(ctx.platform.store.values, contains('left_halfway'));

      await ctx.session.player.unpause();
      await ctx.settle();
      expect(ctx.platform.store.values, isNot(contains('left_halfway')));
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('nothing that was said out there is still on screen when somebody looks', (tester) async {
      final ctx = await watch(tester);
      ctx.session.player.sleep.stopIn(const Duration(minutes: 2));
      hideApp(tester);

      await playOn(tester, ctx, 130);
      expect(ctx.session.player.isIdle, isTrue);
      showApp(tester);
      await ctx.settle();

      expect(ctx.services.toasts.shown.value, isEmpty);
      await ctx.finish();
    });

    testWidgets('what is begun from elsewhere after the end waits for somebody who looks', (tester) async {
      final ctx = await watch(tester);
      hideApp(tester);
      await ctx.settle();
      await ctx.session.player.stop();
      await ctx.settle();

      unawaited(ctx.session.player.play(BaseItemDto(newEpisode(2))));
      await ctx.settle();

      expect(phaseOf(ctx), isNot(PlaybackPhase.playing));
      showApp(tester);
      await ctx.finish();
    });

    testWidgets('the next episode comes at once when it was already announced', (tester) async {
      final ctx = await watch(tester);
      final session = ctx.platform.player.sessions.last..position = ctx.session.player.playback.state.value.duration;
      await ctx.settle();
      session.sink.add(const PlayerEnded());
      await tester.pump();
      expect(ctx.session.player.state.value.phase, QueuePhase.upNext);

      hideApp(tester);
      await ctx.settle();

      expect((phaseOf(ctx), ctx.session.player.hasVideo), (PlaybackPhase.playing, false));
      expect(ctx.session.player.state.value.item!.id, newEpisode(2)['Id']);
      showApp(tester);
      await ctx.finish();
    });
  });

  testWidgets('a film that went on after a while away is followed again', (tester) async {
    final ctx = TestContext(tester, const {});
    await ctx.start();
    await ctx.play(newFilm(1));
    hideApp(tester);
    await ctx.settle();
    showApp(tester);
    await ctx.settle();
    await ctx.session.player.unpause();
    ctx.server.requests.clear();

    await ctx.settle(const Duration(seconds: 30));

    expect(ctx.server.requests.map((request) => request.uri.path), contains('/Sessions/Playing/Progress'));
    await ctx.finish();
  });

  /// What an app has kept that was left during a film.
  Future<Map<String, String>> leaveFilm(WidgetTester tester, {required bool? isComingBack}) async {
    final ctx = TestContext(tester, const {})..platform.isComingBack = isComingBack;
    await ctx.start();
    await ctx.play(newFilm(1), from: _place);
    hideApp(tester);
    await ctx.settle();
    final kept = {...ctx.platform.store.values};
    showApp(tester);
    await ctx.finish();
    return kept;
  }

  for (final (isComingBack, what) in [
    (true, 'is back where it was, paused, when the device ended the app'),
    (false, 'is not back after someone closed the app'),
  ]) {
    testWidgets('a film $what', (tester) async {
      final kept = await leaveFilm(tester, isComingBack: false);
      final ctx = TestContext(tester, {
        'GET /Items': {
          'Items': [newFilm(1)],
        },
        'GET /Items/${newFilm(1)['Id']}': newFilm(1),
      })..platform.isComingBack = isComingBack;
      ctx.platform.store.values.addAll(kept);

      await ctx.start();
      await ctx.settle();

      expect(find.byType(PlayerScreen), isComingBack ? findsOneWidget : findsNothing);
      if (isComingBack) {
        expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
        expect(ctx.session.player.playback.position.value, _place);
      }
      expect(ctx.platform.store.values, isNot(contains('left_halfway')));
      await ctx.finish();
    });
  }

  for (final isReading in [false, true]) {
    final what = isReading ? 'does not cover a book that was opened before' : 'is back';
    testWidgets('a film $what once the server is there, when the device ended the app and the network came late', (
      tester,
    ) async {
      final kept = await leaveFilm(tester, isComingBack: false);
      final path = 'GET /Items/${newFilm(1)['Id']}';
      final ctx = TestContext(tester, {
        'GET /Items': {
          'Items': [newFilm(1)],
        },
        path: const ServerUnreachable('no route'),
      })..platform.isComingBack = true;
      ctx.platform.store.values.addAll(kept);
      await ctx.start();
      await ctx.settle();
      expect(find.byType(PlayerScreen), findsNothing);
      expect(ctx.platform.store.values, contains('left_halfway'));
      if (isReading) {
        openBook(
          tester.element(find.byType(HomeShell)),
          BaseItemDto(const {'Id': 'book', 'Name': 'Tides', 'Type': 'Book'}),
        );
        await ctx.settle();
      }

      ctx.server.answers[path] = newFilm(1);
      ctx.socket.hangUp();
      await ctx.settle(const Duration(seconds: 20));

      expect(find.byType(PlayerScreen), isReading ? findsNothing : findsOneWidget);
      if (!isReading) {
        expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
        expect(ctx.session.player.playback.position.value, _place);
      }
      await ctx.finish();
    });
  }

  testWidgets('a film is kept for the next start when the app has to give up right after somebody came back', (
    tester,
  ) async {
    final sleep = FakeSleep();
    final ctx = TestContext(tester, const {})
      ..platform.isComingBack = false
      ..platform.sleep = sleep;
    await ctx.start();
    await ctx.play(newFilm(1), from: _place);
    hideApp(tester);
    await ctx.settle();
    showApp(tester);
    await ctx.settle();
    expect(ctx.platform.store.values, isNot(contains('left_halfway')));

    final isAway = sleep.fallAsleep();
    await ctx.settle();
    await isAway;

    expect(ctx.platform.store.values, contains('left_halfway'));
    await ctx.finish();
  });

  testWidgets('music goes on as ever for somebody who leaves while the app is about to give up', (tester) async {
    final sleep = FakeSleep();
    final ctx = TestContext(tester, MusicServer(songs: 1).all())
      ..platform.whileHidden = WhileHidden.sound
      ..platform.sleep = sleep;
    ctx.server.answers['GET /Items/${newSong(1)['Id']}'] = newSong(1);
    await ctx.start();
    unawaited(ctx.session.player.playAll([BaseItemDto(newSong(1))]));
    await ctx.settle();
    final isAway = sleep.fallAsleep();
    hideApp(tester);
    await ctx.settle();
    await isAway;
    sleep.wakeUp();

    await ctx.session.goOn();
    await ctx.settle();
    final before = ctx.session.player.playback.position.value;
    ctx.platform.player.sessions.last.position += const Duration(seconds: 1);
    await tester.pump(const Duration(seconds: 1));

    expect(ctx.session.player.playback.position.value, greaterThan(before));
    expect(ctx.socket.isOpen, isTrue);
    showApp(tester);
    await ctx.finish();
  });

  for (final (isComingBack, what) in [(null, 'nothing'), (false, 'the film')]) {
    testWidgets('$what is kept where the device says $isComingBack', (tester) async {
      final kept = await leaveFilm(tester, isComingBack: isComingBack);

      expect(kept.containsKey('left_halfway'), isComingBack != null);
    });
  }

  for (final (goesOn, isAsked) in [(WhileHidden.everything, false), (WhileHidden.music, true)]) {
    testWidgets('whoever has a PIN is ${isAsked ? '' : 'not '}asked for it after ${goesOn.name} went on', (
      tester,
    ) async {
      final ctx = TestContext(tester, const {});
      await ctx.start();
      await ctx.services.accounts.update(ctx.session.account, (known) => known.copyWith(pin: () => '1234'));
      // A computer can close its window long after the start.
      ctx.platform.whileHidden = goesOn;

      hideApp(tester);
      await tester.pump(lockedReturnLimit);
      showApp(tester);
      await ctx.settle();

      expect(find.byType(PeopleScreen), isAsked ? findsOneWidget : findsNothing);
      await ctx.finish();
    });
  }

  group('a window that closes', () {
    /// On a Mac where a film or a song plays. The app still has another window, so Flutter says nothing of all this.
    Future<TestContext> given(WidgetTester tester, {bool isMusic = false}) async {
      final title = _newTitle(isMusic: isMusic);
      final ctx = TestContext(tester, {
        'POST /Items/title/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': title['MediaSources']},
      });
      ctx.platform
        ..setWindow(isThere: true)
        ..sleep = FakeSleep();
      await ctx.start();
      await ctx.play(title);
      await ctx.settle();
      return ctx;
    }

    for (final (isMusic, isCovered) in [(false, false), (false, true), (true, false), (true, true)]) {
      testWidgets('${isMusic ? 'leaves a song on' : 'stops a film'}${isCovered ? ' behind other windows' : ''}', (
        tester,
      ) async {
        final ctx = await given(tester, isMusic: isMusic);
        if (isCovered) {
          hideApp(tester);
          await ctx.settle();
        }
        expect(ctx.session.player.isMoving, isTrue);

        ctx.platform.setWindow(isThere: false);
        await ctx.settle();

        expect(ctx.session.player.isMoving, isMusic);
        expect(ctx.socket.isOpen, isMusic);
        expect(ctx.platform.isScreenKeptOn, isFalse);
        expect(ctx.server.to('/Sessions/Playing/Stopped'), hasLength(isMusic ? 0 : 1));

        ctx.platform.setWindow(isThere: true);
        await ctx.settle();

        expect(ctx.session.player.isMoving, isMusic);
        expect(ctx.session.player.hasVideo, !isMusic);
        expect(ctx.socket.isOpen, isTrue);
        if (isCovered) {
          showApp(tester);
        }
        await ctx.finish();
      });
    }

    testWidgets('is still gone when another window of the app comes to the front', (tester) async {
      final ctx = await given(tester);
      hideApp(tester);
      ctx.platform.setWindow(isThere: false);
      await ctx.settle();

      showApp(tester);
      await ctx.settle();
      expect(ctx.socket.isOpen, isFalse);

      ctx.platform.setWindow(isThere: true);
      await ctx.settle();
      expect(ctx.socket.isOpen, isTrue);
      await ctx.finish();
    });

    testWidgets('has whoever has a PIN asked for it when it is back', (tester) async {
      final ctx = await given(tester);
      await ctx.services.accounts.update(ctx.session.account, (known) => known.copyWith(pin: () => '1234'));

      ctx.platform.setWindow(isThere: false);
      await tester.pump(lockedReturnLimit);
      ctx.platform.setWindow(isThere: true);
      await ctx.settle();

      expect(find.byType(PeopleScreen), findsOneWidget);
      await ctx.finish();
    });

    for (final isMusic in [false, true]) {
      testWidgets('leaves ${isMusic ? 'only music' : 'nothing'} to go on with once the computer is awake', (
        tester,
      ) async {
        final ctx = await given(tester, isMusic: isMusic);
        ctx.platform.setWindow(isThere: false);
        await ctx.settle();
        await ctx.platform.sleep!.fallAsleep();
        await ctx.settle();
        expect(ctx.socket.isOpen, isFalse);

        ctx.platform.sleep!.wakeUp();
        await ctx.settle();

        expect(ctx.socket.isOpen, isMusic);
        expect(ctx.session.player.isMoving, isMusic);

        ctx.platform.setWindow(isThere: true);
        await ctx.settle();
        expect(ctx.socket.isOpen, isTrue);
        await ctx.finish();
      });
    }
  });

  testWidgets('a computer sleeps once the server knows where the film stopped, and it waits there', (tester) async {
    final report = Completer<Object?>();
    final title = _newTitle(isMusic: false);
    final ctx = TestContext(tester, {
      'POST /Items/title/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': title['MediaSources']},
      'POST /Sessions/Playing/Stopped': report,
    });
    ctx.platform.whileHidden = WhileHidden.everything;
    final sleep = ctx.platform.sleep = FakeSleep();
    await ctx.start();
    await ctx.play(title);
    await ctx.settle();

    var isAsleep = false;
    unawaited(sleep.fallAsleep().then((_) => isAsleep = true));
    await ctx.settle();
    expect(isAsleep, isFalse);
    report.complete(null);
    await ctx.settle();

    expect(isAsleep, isTrue);
    expect(ctx.socket.isOpen, isFalse);

    sleep.wakeUp();
    await ctx.settle();

    expect(ctx.socket.isOpen, isTrue);
    expect(ctx.session.player.isMoving, isFalse);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('a film has its picture back once a computer that woke up reaches the server', (tester) async {
    final title = _newTitle(isMusic: false);
    final ctx = TestContext(tester, {
      'POST /Items/title/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': title['MediaSources']},
    });
    ctx.platform.whileHidden = WhileHidden.everything;
    final sleep = ctx.platform.sleep = FakeSleep();
    await ctx.start();
    await ctx.play(title, from: _place);
    await ctx.settle();
    await sleep.fallAsleep();
    // Whether the server is there at all is asked first.
    final answer = Completer<Object?>();
    ctx.server.answers['GET /Users/Me'] = answer;
    final sessions = ctx.platform.player.sessions;

    sleep.wakeUp();
    await ctx.settle();
    expect(sessions, hasLength(1));

    answer.complete(const {'Id': 'person'});
    await ctx.settle();

    expect(sessions, hasLength(2));
    expect(sessions.last.log, ['seek ${_place.inSeconds}']);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
    await ctx.finish();
  });

  testWidgets('a film has its picture back when the computer woke up before the server knew that it sleeps', (
    tester,
  ) async {
    final report = Completer<Object?>();
    final title = _newTitle(isMusic: false);
    final ctx = TestContext(tester, {
      'POST /Items/title/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': title['MediaSources']},
      'POST /Sessions/Playing/Stopped': report,
    });
    ctx.platform.whileHidden = WhileHidden.everything;
    final sleep = ctx.platform.sleep = FakeSleep();
    await ctx.start();
    await ctx.play(title, from: _place);
    await ctx.settle();
    unawaited(sleep.fallAsleep());
    await ctx.settle();

    sleep.wakeUp();
    await ctx.settle();
    report.complete(null);
    await ctx.settle();

    expect(ctx.platform.player.sessions, hasLength(2));
    expect(ctx.socket.isOpen, isTrue);
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.paused);
    await ctx.finish();
  });

  for (final (what, comeBack) in [
    (
      'its window was away',
      (WidgetTester tester, FakeSleep sleep) {
        hideApp(tester);
        showApp(tester);
      },
    ),
    ('it woke up', (WidgetTester tester, FakeSleep sleep) => sleep.wakeUp()),
  ]) {
    testWidgets('a film is kept once more by a computer that sleeps again after $what', (tester) async {
      final ctx = TestContext(tester, const {})..platform.isComingBack = false;
      ctx.platform.whileHidden = WhileHidden.everything;
      final sleep = ctx.platform.sleep = FakeSleep();
      await ctx.start();
      await ctx.play(newFilm(1), from: _place);
      await sleep.fallAsleep();
      comeBack(tester, sleep);
      await ctx.settle();
      expect(ctx.platform.store.values, isNot(contains('left_halfway')));
      ctx.server.requests.clear();

      await sleep.fallAsleep();

      expect(ctx.platform.store.values, contains('left_halfway'));
      expect(ctx.server.requests.map((request) => request.uri.path), contains('/Sessions/Playing/Stopped'));
      await ctx.finish();
    });
  }

  testWidgets('a computer that wakes up in sight has its line to the server back', (tester) async {
    final ctx = TestContext(tester, const {});
    final sleep = ctx.platform.sleep = FakeSleep();
    ctx.platform.whileHidden = WhileHidden.music;
    await ctx.start();
    await sleep.fallAsleep();
    expect(ctx.socket.isOpen, isFalse);

    sleep.wakeUp();
    await ctx.settle();

    expect(ctx.socket.isOpen, isTrue);
    await ctx.finish();
  });
}
