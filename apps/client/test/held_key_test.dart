import 'package:client/components/mark_label.dart';
import 'package:client/components/mark_motion.dart';
import 'package:client/constants.dart';
import 'package:client/i18n.dart';
import 'package:client/screens/music/now_playing_screen.dart';
import 'package:client/screens/player/seek_bubble.dart';
import 'package:client/screens/player/timeline.dart';
import 'package:client/screens/player_controls.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/remote/control_screen.dart';
import 'package:client/screens/remote/control_timeline.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'held_key.dart';
import 'live_tv_server.dart';
import 'music_server.dart';
import 'other_device.dart';

/// Holding an arrow while a film plays.
void main() {
  Iterable<String> jumps(TestContext ctx) =>
      ctx.platform.player.sessions.last.log.where((entry) => entry.startsWith('seek'));

  TimelineTrack track(WidgetTester tester) => tester.widget<TimelineTrack>(find.byType(TimelineTrack));

  Duration? target(WidgetTester tester) => track(tester).target;

  double mark(WidgetTester tester) => track(tester).mark.value;

  /// What is said above the mark.
  String told(WidgetTester tester) => tester
      .widget<RichText>(find.descendant(of: find.byType(SeekBubble), matching: find.byType(RichText)).last)
      .text
      .toPlainText();

  /// Two hours long, and at 20:00.
  Future<TestContext> play(WidgetTester tester, {Size? phone}) async {
    final ticks = const Duration(hours: 2).inTicks;
    final sources = [
      {...(newFilm(500)['MediaSources']! as List<Object?>).first! as Map<String, Object?>, 'RunTimeTicks': ticks},
    ];
    final ctx = TestContext(tester, {
      'POST /Items/m500/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': sources},
    });
    await ctx.start(phone: phone);
    await ctx.play({
      ...newFilm(500),
      'RunTimeTicks': ticks,
      'MediaSources': sources,
    }, from: const Duration(minutes: 20));
    ctx.platform.player.sessions.last.log.clear();
    return ctx;
  }

  testWidgets('the mark moves with every frame, and only it does', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(milliseconds: 700));

    final places = <double>[];
    final lines = <TimelineTrack>{};
    await passFrames(
      ctx,
      const Duration(milliseconds: 480),
      onFrame: () {
        places.add(mark(tester));
        lines.add(track(tester));
      },
    );
    expect(places, hasLength(30));
    for (var i = 1; i < places.length; i++) {
      expect(places[i], greaterThan(places[i - 1]));
    }
    expect(lines.length, lessThanOrEqualTo(11), reason: 'the rest is built only when there is more to tell');

    await tester.sendKeyUpEvent(right);
    await ctx.finish();
  });

  testWidgets('its picture and its time go along with it', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(seconds: 3));

    // Where a layer is painted, which is all that changes for a frame.
    final line = tester.getRect(find.byType(TimelineTrack));
    expect(
      tester.getCenter(find.byType(SeekBubble)).dx,
      moreOrLessEquals(line.left + line.width * mark(tester), epsilon: 1),
    );
    final before = tester.getCenter(find.byType(SeekBubble)).dx;
    await tester.pump(frame);
    expect(tester.getCenter(find.byType(SeekBubble)).dx, greaterThan(before));

    await tester.sendKeyUpEvent(right);
    await ctx.finish();
  });

  testWidgets('says beside the time how fast it goes, and nothing once it stands', (tester) async {
    final ctx = await play(tester);
    await tester.sendKeyDownEvent(left);
    await passFrames(ctx, const Duration(milliseconds: 390));
    expect(told(tester), '19:50');
    await tester.sendKeyUpEvent(left);

    final signs = <String>[];
    await holdDown(
      ctx,
      right,
      const Duration(seconds: 3),
      onFrame: () {
        final words = told(tester).split(RegExp(' +'));
        if (words.length > 1 && signs.lastOrNull != words.last) {
          signs.add(words.last);
        }
      },
    );
    expect(signs, ['›', '››', '›››']);

    await tester.sendKeyUpEvent(right);
    await tester.pump();
    expect(told(tester), formatted(target(tester)!));
    await ctx.finish();
  });

  testWidgets('glides back a little when the key is let go, and the film goes there once', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(seconds: 3));
    final farthest = mark(tester);
    await tester.sendKeyUpEvent(right);
    await tester.pump();
    final share = target(tester)!.inMilliseconds / const Duration(hours: 2).inMilliseconds;
    expect(share, lessThan(farthest));

    final glide = <double>[];
    await passFrames(ctx, markGlide + frame, onFrame: () => glide.add(mark(tester)));
    expect(glide.first, inExclusiveRange(share, farthest));
    expect(glide.last, moreOrLessEquals(share, epsilon: 0.0001));
    expect(jumps(ctx), isEmpty);

    final place = target(tester)!;
    await ctx.settle(heldScrubDelay);
    expect(jumps(ctx), ['seek ${place.inSeconds}']);
    expect(target(tester), isNull);
    await ctx.finish();
  });

  testWidgets('a press moves the mark there in a short glide', (tester) async {
    final ctx = await play(tester);
    await ctx.press([down, up]);
    final before = mark(tester);
    await tester.sendKeyDownEvent(right);
    await tester.sendKeyUpEvent(right);
    await tester.pump();
    await tester.pump(markGlide ~/ 2);
    expect(mark(tester), inExclusiveRange(before, before + 30 / 7200));
    await tester.pump(markGlide);
    expect(mark(tester), moreOrLessEquals(before + 30 / 7200, epsilon: 0.0005));
    await ctx.settle();
    expect(jumps(ctx), hasLength(1));
    await ctx.finish();
  });

  testWidgets('OK goes there in the middle of it, and the key does nothing more', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(seconds: 2));
    await sendKey(tester, select);
    await tester.pump();
    expect(jumps(ctx), hasLength(1));
    expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);

    await tester.sendKeyRepeatEvent(right);
    await passFrames(ctx, const Duration(milliseconds: 300));
    expect(target(tester), isNull);
    await tester.sendKeyUpEvent(right);
    await ctx.settle(heldScrubDelay * 2);
    expect(jumps(ctx), hasLength(1));
    await ctx.finish();
  });

  testWidgets('Back leaves the film where it is, and on the screen', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(seconds: 2));
    await ctx.back();
    await tester.sendKeyRepeatEvent(right);
    await tester.sendKeyUpEvent(right);
    await ctx.settle(heldScrubDelay * 2);

    expect(jumps(ctx), isEmpty);
    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(ctx.session.player.playback.position.value, lessThan(const Duration(minutes: 21)));
    await ctx.finish();
  });

  testWidgets('a key for fast forward does the same, and J on a keyboard goes back', (tester) async {
    final ctx = await play(tester);
    for (final (key, isOn) in [(LogicalKeyboardKey.mediaFastForward, true), (LogicalKeyboardKey.keyJ, false)]) {
      final before = ctx.session.player.playback.position.value;
      await holdDown(ctx, key, const Duration(seconds: 2));
      expect(track(tester).target! > before, isOn);
      await tester.sendKeyUpEvent(key);
      await ctx.settle(heldScrubDelay);
    }
    expect(jumps(ctx), hasLength(2));
    await ctx.finish();
  });

  testWidgets('the title has made room, and is back after it', (tester) async {
    final ctx = await play(tester);
    await holdDown(ctx, right, const Duration(seconds: 1));
    bool isTitleShown() => tester
        .widget<Visibility>(find.ancestor(of: find.text('Film 500'), matching: find.byType(Visibility)).first)
        .visible;
    expect(find.byType(PlayerControls), findsOneWidget);
    expect(isTitleShown(), isFalse);
    await tester.sendKeyUpEvent(right);
    await ctx.settle(heldScrubDelay);
    expect(isTitleShown(), isTrue);
    expect(find.byType(AboveMark), findsNothing);
    await ctx.finish();
  });

  group('beside the picture', () {
    Iterable<String> times(WidgetTester tester) => tester
        .widgetList<Text>(find.descendant(of: find.byType(SeekStep), matching: find.byType(Text)))
        .map((text) => text.data!);

    testWidgets('is where the next press leads, once the key is let go', (tester) async {
      final ctx = await play(tester);
      await tester.sendKeyDownEvent(right);
      await tester.sendKeyUpEvent(right);
      await tester.pump();
      expect(find.byType(SeekStep), findsNothing, reason: 'a press is a skip');

      await holdDown(ctx, right, const Duration(seconds: 3));
      expect(find.byType(SeekStep), findsNothing);
      await tester.sendKeyUpEvent(right);
      await tester.pump();
      final there = target(tester)!;
      String at(int seconds) => formatted(there + Duration(seconds: seconds));
      expect(times(tester), [at(-30), at(60)]);

      await sendKey(tester, left);
      await tester.pump();
      expect(times(tester), [at(-60), at(-20)]);
      final steps = find.byType(SeekStep);
      final middle = tester.getRect(find.byType(SeekBubble));
      expect(tester.getRect(steps.first).right, lessThan(middle.left));
      expect(tester.getRect(steps.last).left, greaterThan(middle.right));

      await ctx.settle(heldScrubDelay);
      expect(jumps(ctx), hasLength(1));
      await ctx.finish();
    });

    testWidgets('is nothing where there is nothing more to go to', (tester) async {
      final ctx = await play(tester);
      await holdDown(ctx, left, const Duration(seconds: 5));
      await tester.sendKeyUpEvent(left);
      await tester.pump();
      expect(target(tester), Duration.zero);
      expect(times(tester), hasLength(1));
      await ctx.finish();
    });
  });

  group('with a keyboard on a phone', () {
    for (final (name, phone, stepCount) in [('lying', const Size(844, 390), 2), ('upright', const Size(390, 844), 0)]) {
      testWidgets('$name, the same is to be seen, and a skip needs none of it', (tester) async {
        final ctx = await play(tester, phone: phone);
        // The first key after a finger only says where someone is.
        await sendKey(tester, right);
        await ctx.settle();
        expect(jumps(ctx), isEmpty);

        await tester.sendKeyDownEvent(right);
        await tester.sendKeyUpEvent(right);
        await tester.pump();
        expect(target(tester), isNotNull);
        expect(find.byType(SeekBubble), findsNothing);

        await holdDown(ctx, right, const Duration(seconds: 2));
        expect(told(tester), endsWith('›'));
        await tester.sendKeyUpEvent(right);
        await tester.pump();
        expect(told(tester), startsWith(formatted(target(tester)!)));
        expect(find.byType(SeekStep), findsNWidgets(stepCount));
        for (final part in find.byType(SeekStep).evaluate()) {
          final place = tester.getRect(find.byWidget(part.widget));
          expect(place.left, greaterThanOrEqualTo(0));
          expect(place.right, lessThanOrEqualTo(phone.width));
        }

        await ctx.settle(heldScrubDelay);
        expect(find.byType(SeekBubble), findsNothing);
        expect(jumps(ctx), hasLength(1));
        await ctx.finish();
      });
    }
  });

  testWidgets('on a channel a held key ends at live, and goes there', (tester) async {
    final server = LiveTvServer(tester, ahead: const Duration(hours: 1));
    server.context.platform.relay = FakeRelay();
    final ctx = await server.open();
    await ctx.press([select]);
    await ctx.press([select]);
    final playback = ctx.session.player.playback;
    await holdDown(ctx, left, const Duration(milliseconds: 1200));
    await ctx.shoot('live-run-back');
    await tester.sendKeyUpEvent(left);
    await tester.pump();
    await ctx.shoot('live-after');
    expect(target(tester), isNotNull);
    await ctx.settle(heldScrubDelay);
    expect(playback.isBehind, isTrue);

    await holdDown(ctx, right, const Duration(seconds: 6));
    await tester.sendKeyUpEvent(right);
    await tester.pump();
    await ctx.shoot('live-at-the-end');
    expect(told(tester), t('live'));
    await ctx.settle(heldScrubDelay);
    expect(playback.isAtLive, isTrue);
    await ctx.finish();
  });

  group('in a song', () {
    Iterable<String> jumps(TestContext ctx) => ctx.playing.log.where((entry) => entry.startsWith('seek'));

    /// Three minutes long, and at 10 seconds.
    Future<TestContext> listen(WidgetTester tester) async {
      final ctx = TestContext(tester, MusicServer(songs: 2).all());
      await ctx.start();
      await ctx.playSongs(2);
      await ctx.playUntil(const Duration(seconds: 10));
      await ctx.press([up]);
      ctx.playing.log.clear();
      return ctx;
    }

    List<String> labels(WidgetTester tester) => [
      for (final text in tester.widgetList<RichText>(
        find.descendant(of: find.byType(MarkLabel), matching: find.byType(RichText)),
      ))
        text.text.toPlainText(),
    ];

    testWidgets('a press goes ten seconds as soon as it is let go', (tester) async {
      final ctx = await listen(tester);
      await sendKey(tester, right);
      await tester.pump();
      expect(jumps(ctx), ['seek 20']);
      expect(labels(tester), isEmpty);
      await ctx.finish();
    });

    testWidgets('a press counts at once when the next key leaves the line before it is let go', (tester) async {
      final ctx = await listen(tester);
      await tester.sendKeyDownEvent(right);
      await tester.pump();
      expect(jumps(ctx), isEmpty);
      await sendKey(tester, down);
      await tester.pump();
      expect(jumps(ctx), ['seek 20']);
      await tester.sendKeyUpEvent(right);
      await ctx.settle(firstRepeatTimeout);
      expect(jumps(ctx), hasLength(1));
      await ctx.finish();
    });

    testWidgets('a held key runs, and the song goes there once', (tester) async {
      final ctx = await listen(tester);
      await holdDown(ctx, right, const Duration(seconds: 2));
      expect(jumps(ctx), isEmpty);
      expect(labels(tester), [matches(r'^\d+:\d\d  ›+$')]);

      await tester.sendKeyUpEvent(right);
      await tester.pump();
      expect(labels(tester), hasLength(3), reason: 'where the next presses lead');
      await sendKey(tester, left);
      await tester.pump();
      expect(jumps(ctx), isEmpty);

      await ctx.settle(heldScrubDelay);
      expect(jumps(ctx), hasLength(1));
      expect(labels(tester), isEmpty);
      await ctx.finish();
    });

    testWidgets('OK goes there at once and pauses nothing, and Back leaves the song and the page as they were', (
      tester,
    ) async {
      final ctx = await listen(tester);
      await holdDown(ctx, right, const Duration(seconds: 2));
      await tester.sendKeyUpEvent(right);
      await ctx.back();
      await ctx.settle(heldScrubDelay * 2);
      expect(jumps(ctx), isEmpty);
      expect(find.byType(NowPlayingScreen), findsOneWidget);

      await holdDown(ctx, right, const Duration(seconds: 2));
      await tester.sendKeyUpEvent(right);
      await sendKey(tester, select);
      await tester.pump();
      expect(jumps(ctx), hasLength(1));
      expect(ctx.session.player.playback.state.value.phase, PlaybackPhase.playing);
      await ctx.back();
      expect(find.byType(NowPlayingScreen), findsNothing);
      await ctx.finish();
    });
  });

  group('on another device', () {
    /// A film there, 40 minutes into two hours, with its controls open here.
    Future<TestContext> control(WidgetTester tester) async {
      final playing = newDevice(item: newPlayingFilm(3), play: {'PositionTicks': const Duration(minutes: 40).inTicks});
      final ctx = TestContext(tester, {
        'GET /Sessions': [playing],
        'POST /Sessions/s2/Playing/Seek': 204,
        'POST /Sessions/s2/Playing/Pause': 204,
        'GET /Items/m3': newFilm(3),
      });
      await ctx.start();
      await ctx.session.devices.choose(SessionInfoDto(playing));
      openControls(tester.state(find.byType(Navigator).first));
      await ctx.settle();
      tester.widget<ControlTimeline>(find.byType(ControlTimeline)).focusNode.requestFocus();
      await tester.pump();
      return ctx;
    }

    Iterable<int> jumps(TestContext ctx) => ctx.server
        .to('/Sessions/s2/Playing/Seek')
        .map((request) => int.parse(request.uri.queryParameters['seekPositionTicks']!).ticks.inSeconds);

    testWidgets('a held key runs, and the device hears of one jump', (tester) async {
      final ctx = await control(tester);
      await holdDown(ctx, right, const Duration(seconds: 2));
      expect(find.byType(MarkLabel), findsOneWidget);
      expect(find.textContaining('›', findRichText: true), findsOneWidget);
      expect(jumps(ctx), isEmpty);
      await ctx.shoot('device-run');

      await tester.sendKeyUpEvent(right);
      await tester.pump();
      await ctx.shoot('device-after');
      final there = target(tester)!;
      await ctx.settle(heldScrubDelay);
      expect(jumps(ctx), [there.inSeconds]);
      expect(there, greaterThan(const Duration(minutes: 43)));
      await ctx.finish();
    });

    testWidgets('OK goes there at once, and Back forgets the place and stays', (tester) async {
      final ctx = await control(tester);
      await sendKey(tester, right);
      await tester.pump();
      await sendKey(tester, select);
      await tester.pump();
      expect(jumps(ctx), hasLength(1));
      expect(ctx.server.to('/Sessions/s2/Playing/Pause'), isEmpty);

      await sendKey(tester, right);
      await tester.pump();
      await ctx.back();
      expect(target(tester), isNull);
      await ctx.settle(scrubDelay * 2);
      expect(jumps(ctx), hasLength(1));
      expect(find.byType(ControlScreen), findsOneWidget);
      await ctx.finish();
    });
  });
}

String formatted(Duration time) => '${time.inMinutes}:${'${time.inSeconds % 60}'.padLeft(2, '0')}';
