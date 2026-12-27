import 'package:client/components/button_row.dart';
import 'package:client/components/option_menu.dart';
import 'package:client/constants.dart';
import 'package:client/i18n.dart';
import 'package:client/platform/platform.dart';
import 'package:client/screens/player/offer_view.dart';
import 'package:client/screens/player/seek_bubble.dart';
import 'package:client/screens/player/timeline.dart';
import 'package:client/screens/player_controls.dart';
import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/thumbs.dart';
import 'harness.dart';
import 'held_key.dart';
import 'live_tv_server.dart';

/// A thumb on the touch surface of an Apple TV's remote, while a film plays.
void main() {
  Iterable<String> jumps(TestContext ctx) =>
      ctx.platform.player.sessions.last.log.where((entry) => entry.startsWith('seek'));

  TimelineTrack track(WidgetTester tester) => tester.widget<TimelineTrack>(find.byType(TimelineTrack));

  Duration? target(WidgetTester tester) => track(tester).target;

  SurfaceUse use(TestContext ctx) => ctx.platform.remoteSurface!.use;

  /// Lets that much of the film go by.
  Future<void> watchOn(TestContext ctx, Duration duration) async {
    for (var passed = Duration.zero; passed < duration; passed += playbackTick) {
      if (!ctx.session.player.playback.isPaused.value) {
        ctx.platform.player.sessions.last.position += playbackTick;
      }
      await ctx.tester.pump(playbackTick);
    }
  }

  /// Lets a [thumb] do that, frame by frame. With [isLifted] it leaves the surface afterwards.
  Future<void> feel(TestContext ctx, ThumbRecording thumb, {bool isLifted = true}) async {
    final surface = ctx.platform.remoteSurface!;
    var passed = 0;
    late ThumbSpot spot;
    for (final (index, (time, x, y)) in thumb.moments.indexed) {
      final gap = Duration(milliseconds: time - passed);
      ctx.platform.player.sessions.last.position += gap;
      await ctx.tester.pump(gap);
      passed = time;
      spot = (x: x, y: y);
      surface.feel(index == 0 ? ThumbPhase.down : ThumbPhase.move, spot);
    }
    if (isLifted) {
      surface.feel(ThumbPhase.up, spot);
    }
    await ctx.tester.pump();
  }

  /// Two hours long, and at 20:00, with nothing on the screen but the picture.
  Future<TestContext> watch(WidgetTester tester, {Map<String, Object?> answers = const {}}) async {
    final ticks = const Duration(hours: 2).inTicks;
    final source = (newFilm(500)['MediaSources']! as List<Object?>).first! as Map<String, Object?>;
    final sources = [
      {...source, 'RunTimeTicks': ticks, 'HasSegments': answers.isNotEmpty},
    ];
    final ctx = TestContext(tester, {
      'POST /Items/m500/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': sources},
      ...answers,
    });
    ctx.platform.remoteSurface = FakeSurface();
    await ctx.start();
    expect(use(ctx), SurfaceUse.arrows);
    await ctx.play({
      ...newFilm(500),
      'RunTimeTicks': ticks,
      'MediaSources': sources,
    }, from: const Duration(minutes: 20));
    await watchOn(ctx, const Duration(seconds: 5));
    expect(find.byType(PlayerControls), findsNothing);
    ctx.platform.player.sessions.last.log.clear();
    return ctx;
  }

  Future<TestContext> onLine(WidgetTester tester) async {
    final ctx = await watch(tester);
    await feel(ctx, ThumbRecording.flick);
    expect(find.byType(PlayerControls), findsOneWidget);
    return ctx;
  }

  testWidgets('swipes are arrows until a film is there, and after it', (tester) async {
    final ctx = await watch(tester);
    expect(use(ctx), SurfaceUse.thumb);
    await ctx.back();
    expect(find.byType(PlayerControls), findsNothing);
    expect(use(ctx), SurfaceUse.arrows);
    await ctx.finish();
  });

  for (final thumb in [ThumbRecording.fast, ThumbRecording.flick, ThumbRecording.up, ThumbRecording.circle]) {
    testWidgets('before the bare picture ${thumb.of} brings the line, and the film goes on', (tester) async {
      final ctx = await watch(tester);
      await feel(ctx, thumb);
      await ctx.settle();

      expect(find.byType(PlayerControls), findsOneWidget);
      expect(track(tester).hasFocus, isTrue);
      expect(target(tester), isNull);
      await watchOn(ctx, const Duration(seconds: 5));
      expect(find.byType(PlayerControls), findsNothing);
      expect(jumps(ctx), isEmpty);
      await ctx.finish();
    });
  }

  final resting = ThumbRecording.resting;
  for (final thumb in [
    ThumbRecording.brushing,
    ThumbRecording.through(resting.of, resting.moments.take(300).toList()),
  ]) {
    testWidgets('before the bare picture ${thumb.of} does nothing at all', (tester) async {
      final ctx = await watch(tester);
      await feel(ctx, thumb);
      expect(find.byType(PlayerControls), findsNothing);
      expect(jumps(ctx), isEmpty);
      await ctx.finish();
    });
  }

  testWidgets('on the line a thumb takes the mark with every frame, and OK goes there', (tester) async {
    final ctx = await onLine(tester);
    final marks = <double>[];
    await feel(ctx, ThumbRecording.flick);
    expect(use(ctx), SurfaceUse.thumbAndOk);
    await passFrames(ctx, const Duration(milliseconds: 160), onFrame: () => marks.add(track(tester).mark.value));
    for (var i = 1; i < marks.length; i++) {
      expect(marks[i], greaterThan(marks[i - 1]));
    }
    expect(find.byType(SeekBubble), findsOneWidget);
    expect(find.byType(SeekStep), findsNothing);
    await ctx.shoot('thumb-gliding');

    await ctx.settle();
    expect(track(tester).mark.value, closeTo(target(tester)!.inSeconds / 7200, 0.001));
    expect(find.byType(SeekStep), findsNWidgets(2), reason: 'where the ring leads from there');
    await ctx.shoot('thumb-after');
    await watchOn(ctx, const Duration(seconds: 6));
    expect(jumps(ctx), isEmpty);
    expect(find.byType(PlayerControls), findsOneWidget);

    final place = target(tester)!.inSeconds;
    await ctx.press([enterKey]);
    expect(jumps(ctx), ['seek $place']);
    expect(ctx.session.player.playback.isPaused.value, isFalse);
    expect(use(ctx), SurfaceUse.thumb);
    await ctx.finish();
  });

  testWidgets('nothing is drawn any more once the mark stands', (tester) async {
    final ctx = await onLine(tester);
    await feel(ctx, ThumbRecording.slow, isLifted: false);
    // The marks and what stands above them glide to their place.
    await ctx.settle(const Duration(milliseconds: 600));
    expect(target(tester), isNotNull);
    expect(tester.binding.transientCallbackCount, 0);
    await ctx.finish();
  });

  testWidgets('after a pause OK plays on from the mark', (tester) async {
    final ctx = await onLine(tester);
    await ctx.press([enterKey]);
    expect(ctx.session.player.playback.isPaused.value, isTrue);
    await feel(ctx, ThumbRecording.slow);
    await watchOn(ctx, const Duration(seconds: 30));
    expect(target(tester), isNotNull, reason: 'nobody misses anything');
    ctx.platform.player.sessions.last.log.clear();

    await ctx.press([enterKey]);
    expect(ctx.platform.player.sessions.last.log, [startsWith('seek 12'), 'play']);
    await ctx.finish();
  });

  testWidgets('Back forgets the mark, and so does time while the film plays', (tester) async {
    final ctx = await onLine(tester);
    await feel(ctx, ThumbRecording.fast);
    await ctx.back();
    expect(target(tester), isNull);
    expect(find.byType(PlayerControls), findsOneWidget);

    await feel(ctx, ThumbRecording.fast);
    await watchOn(ctx, thumbPatience);
    expect(find.byType(SeekBubble), findsNothing);
    await watchOn(ctx, const Duration(seconds: 5));
    expect(find.byType(PlayerControls), findsNothing);
    expect(jumps(ctx), isEmpty);
    await ctx.finish();
  });

  testWidgets('up and down are arrows on the line, and swipes are the engine\'s among the buttons', (tester) async {
    final ctx = await onLine(tester);
    await feel(ctx, ThumbRecording.down);
    await ctx.settle(const Duration(milliseconds: 100));
    expect(track(tester).hasFocus, isFalse);
    expect(use(ctx), SurfaceUse.arrows);

    await ctx.press([up]);
    expect(track(tester).hasFocus, isTrue);
    expect(use(ctx), SurfaceUse.thumb);
    await ctx.finish();
  });

  testWidgets('a mark that waits is forgotten away from the line', (tester) async {
    final ctx = await onLine(tester);
    await feel(ctx, ThumbRecording.fast);
    await ctx.press([down]);
    expect(target(tester), isNull);
    await ctx.press([enterKey]);
    expect(jumps(ctx), isEmpty);
    await ctx.finish();
  });

  testWidgets('a menu before the film has its swipes as arrows', (tester) async {
    final ctx = await onLine(tester);
    await ctx.press([down]);
    final row = tester.widget<ButtonRow>(find.byType(ButtonRow).first);
    final index = row.actions.indexWhere((action) => action.label == t('subtitles') || action.label == t('audio'));
    await ctx.press([for (var i = 0; i < index; i++) right, select]);
    expect(find.byWidgetPredicate((widget) => widget is OptionList), findsOneWidget);
    expect(use(ctx), SurfaceUse.arrows);
    await ctx.back();
    await ctx.press([up]);
    expect(use(ctx), SurfaceUse.thumb);
    await ctx.finish();
  });

  testWidgets('a swipe while something is offered leads to the line, and skips nothing', (tester) async {
    final ctx = await watch(
      tester,
      answers: {
        'GET /MediaSegments/source500': newPage([
          {
            'Id': 'intro',
            'Type': 'Intro',
            'StartTicks': const Duration(minutes: 20).inTicks,
            'EndTicks': const Duration(minutes: 22).inTicks,
          },
        ]),
      },
    );
    expect(find.byType(OfferView), findsOneWidget);
    expect(use(ctx), SurfaceUse.thumb);
    await feel(ctx, ThumbRecording.flick);
    await ctx.settle();
    expect(track(tester).hasFocus, isTrue);
    expect(jumps(ctx), isEmpty);
    await ctx.finish();
  });

  testWidgets('behind the screensaver swipes are arrows, which end it', (tester) async {
    final ctx = await onLine(tester);
    ctx.services.idle.rest();
    expect(use(ctx), SurfaceUse.arrows);
    await ctx.press([left]);
    expect(use(ctx), SurfaceUse.thumb);
    expect(jumps(ctx), isEmpty);
    await ctx.finish();
  });

  testWidgets('on a channel a thumb goes back, and to live again', (tester) async {
    final server = LiveTvServer(tester, ahead: const Duration(hours: 1));
    server.context.platform
      ..relay = FakeRelay()
      ..remoteSurface = FakeSurface();
    final ctx = await server.open();
    await ctx.press([select]);
    await ctx.press([select]);
    final playback = ctx.session.player.playback;
    for (var i = 0; i < 3; i++) {
      await feel(ctx, ThumbRecording.fast.mirrored);
    }
    await ctx.press([enterKey]);
    expect(playback.isBehind, isTrue);

    for (var i = 0; i < 8; i++) {
      await feel(ctx, ThumbRecording.fast);
    }
    await ctx.press([enterKey]);
    expect(playback.isAtLive, isTrue);
    await ctx.finish();
  });
}
