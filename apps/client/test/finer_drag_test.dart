import 'package:client/components/line_mouse.dart';
import 'package:client/constants.dart';
import 'package:client/screens/player/timeline.dart';
import 'package:client/screens/player_screen.dart';
import 'package:client/screens/remote/control_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'fingers.dart';
import 'harness.dart';
import 'held_key.dart';
import 'music_server.dart';
import 'other_device.dart';
import 'test_mouse.dart';

/// A hand that has the mark of a line and goes away from that, up or down.
void main() {
  const window = Size(1280, 800);
  const film = Duration(hours: 2);
  final line = find.byType(LineMouse);

  Offset placeAt(WidgetTester tester, double share) {
    final box = tester.getRect(line);
    return Offset(box.left + box.width * share, box.center.dy);
  }

  /// What stands above the line under a hand.
  String hint(WidgetTester tester) => tester
      .widget<RichText>(find.descendant(of: find.byType(CustomSingleChildLayout), matching: find.byType(RichText)).last)
      .text
      .toPlainText();

  Duration? target(WidgetTester tester) => tester.widget<TimelineTrack>(find.byType(TimelineTrack)).target;

  double mark(WidgetTester tester) => tester.widget<TimelineTrack>(find.byType(TimelineTrack)).mark.value;

  Iterable<String> jumps(TestContext ctx) =>
      ctx.platform.player.sessions.last.log.where((entry) => entry.startsWith('seek'));

  /// Two hours long, with a chapter at half past one.
  Future<TestContext> play(WidgetTester tester, {Size? phone, void Function(FakePlatform platform)? prepare}) async {
    final sources = [
      {
        ...(newFilm(500)['MediaSources']! as List<Object?>).first! as Map<String, Object?>,
        'RunTimeTicks': film.inTicks,
      },
    ];
    final ctx = TestContext(tester, {
      'POST /Items/m500/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': sources},
    });
    prepare?.call(ctx.platform);
    await ctx.start(window: prepare == null && phone == null ? window : null, phone: phone);
    await ctx.play({
      ...newFilm(500),
      'RunTimeTicks': film.inTicks,
      'MediaSources': sources,
      'Chapters': [
        {'StartPositionTicks': 0, 'Name': 'Dusk'},
        {'StartPositionTicks': const Duration(minutes: 90).inTicks, 'Name': 'Dawn'},
      ],
    });
    ctx.platform.player.sessions.last.log.clear();
    return ctx;
  }

  testWidgets('takes the mark less far with each step, says by how much, and goes there once', (tester) async {
    final ctx = await play(tester);
    final start = placeAt(tester, 0.4);
    final hand = await TestMouse(ctx).hold(start);
    expect(hint(tester), '48:00   Dusk');
    final onLine = film ~/ tester.getSize(line).width.round();

    // Up and down nothing moves.
    await hand.moveTo(Offset(start.dx, start.dy - 60));
    await hand.moveTo(Offset(start.dx, start.dy - 160));
    expect(hint(tester), '48:00  ½   Dusk');
    await hand.moveTo(Offset(start.dx + 20, start.dy - 160));
    final half = target(tester)! - film * 0.4;
    expect(half, greaterThan(onLine * 20 * 0.4));
    expect(half, lessThan(onLine * 20 * 0.7));

    await hand.moveTo(Offset(start.dx + 20, 10));
    expect(hint(tester), endsWith('1/16   Dusk'));
    final before = target(tester)!;
    await hand.moveTo(Offset(start.dx + 40, 10));
    expect((target(tester)! - before).inMilliseconds, closeTo(20 * finestScrub.inMilliseconds, 2));

    expect(jumps(ctx), isEmpty);
    final there = target(tester)!;
    await hand.release();
    expect(jumps(ctx), ['seek ${there.inSeconds}']);
    await ctx.finish();
  });

  testWidgets('back at the line the mark glides under the hand again', (tester) async {
    final ctx = await play(tester);
    final start = placeAt(tester, 0.2);
    final hand = await TestMouse(ctx).hold(start);
    await hand.moveTo(Offset(start.dx, 10));
    await hand.moveTo(Offset(placeAt(tester, 0.6).dx, 10));
    final from = mark(tester);
    expect(from, lessThan(0.3));

    await hand.moveTo(placeAt(tester, 0.6));
    final places = [mark(tester)];
    await passFrames(ctx, markGlide + frame, onFrame: () => places.add(mark(tester)));
    expect(places.first, closeTo(from, 0.02));
    expect(places.last, closeTo(0.6, 1e-6));
    expect(places, [...places]..sort());
    expect(places.where((place) => place > from + 0.02 && place < 0.58), hasLength(greaterThan(4)));
    expect(hint(tester), '1:12:00   Dusk');
    await hand.release();
    expect(jumps(ctx), ['seek ${(film * 0.6).inSeconds}']);
    await ctx.finish();
  });

  testWidgets('what counts is where the hand is, also when it lets go while the mark is on its way', (tester) async {
    final ctx = await play(tester);
    final start = placeAt(tester, 0.2);
    final hand = await TestMouse(ctx).hold(start);
    await hand.moveTo(Offset(start.dx, 10));
    await hand.moveTo(Offset(placeAt(tester, 0.6).dx, 10));
    await hand.moveTo(placeAt(tester, 0.6));
    await passFrames(ctx, markGlide * 0.3);
    await hand.release();

    expect(jumps(ctx), ['seek ${(film * 0.6).inSeconds}']);
    await ctx.finish();
  });

  testWidgets('a chapter pulls only from as near as the hand can tell', (tester) async {
    final ctx = await play(tester);
    final chapter = placeAt(tester, 0.75);
    final hand = await TestMouse(ctx).hold(chapter + const Offset(3, 0));
    expect(target(tester), const Duration(minutes: 90));

    await hand.moveTo(Offset(chapter.dx + 3, 10));
    expect(target(tester), isNot(const Duration(minutes: 90)));
    final away = (target(tester)! - const Duration(minutes: 90)).inMilliseconds / finestScrub.inMilliseconds;
    await hand.moveTo(Offset(chapter.dx + 3 - away + 2, 10));
    expect(target(tester), const Duration(minutes: 90));
    await hand.moveTo(Offset(chapter.dx + 3 - away + 8, 10));
    expect(target(tester)!.inMilliseconds, closeTo(const Duration(minutes: 90, seconds: 4).inMilliseconds, 20));
    await hand.release();
    await ctx.finish();
  });

  testWidgets('a remote that points has more room at the line, and Back forgets the place', (tester) async {
    final ctx = await play(tester, prepare: (platform) => platform.isPointedAt = true);
    final pointer = TestMouse(ctx);
    await pointer.moveTo(const Offset(600, 200));
    final start = placeAt(tester, 0.4);
    final hand = await pointer.hold(start);
    // Farther than a mouse is on it.
    final page = tester.getSize(line).width / tester.getRect(line).width;
    await hand.moveTo(placeAt(tester, 0.5) - Offset(0, (pointerLineZone - 1) / page));
    expect(target(tester)!.inSeconds, film.inSeconds ~/ 2);
    await hand.moveTo(placeAt(tester, 0.5) - const Offset(0, 300));
    await hand.moveTo(placeAt(tester, 0.6) - const Offset(0, 300));
    expect(target(tester), lessThan(film * 0.55));

    await ctx.back();
    expect(target(tester), isNull);
    await hand.moveTo(placeAt(tester, 0.7));
    expect(target(tester), isNull);
    await hand.release();
    expect(jumps(ctx), isEmpty);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await ctx.finish();
  });

  testWidgets('goes for a finger, which feels nothing of the places that the mark glides past', (tester) async {
    final felt = feel(tester);
    final ctx = await play(tester, phone: const Size(390, 844));
    ctx.platform.player.sessions.last.position = film * 0.4;
    await ctx.settle();
    final start = placeAt(tester, 0.3);
    final finger = await ctx.fingers.touch(start);
    await finger.moveTo(Offset(start.dx, 20));
    await tester.pump();
    final before = target(tester)!;
    await finger.moveTo(Offset(start.dx + 40, 20));
    await tester.pump();
    expect((target(tester)! - before).inMilliseconds, closeTo(40 * finestScrub.inMilliseconds, 2));
    expect(find.textContaining('  1/', findRichText: true), findsOneWidget);

    await finger.moveTo(Offset(placeAt(tester, 0.6).dx, 20));
    await finger.moveTo(placeAt(tester, 0.6));
    await passFrames(ctx, markGlide + frame);
    expect(mark(tester), closeTo(0.6, 1e-3));
    expect(felt, isEmpty);
    await finger.up();
    await ctx.settle();
    expect(jumps(ctx), hasLength(1));
    await ctx.finish();
  });

  testWidgets('goes for a book that is read out', (tester) async {
    final length = {'RunTimeTicks': const Duration(hours: 10).inTicks};
    final sources = [
      {...(newSong(1)['MediaSources']! as List<Object?>).first! as Map<String, Object?>, ...length},
    ];
    final book = {...length, 'Type': 'AudioBook', 'Album': 'Song 1', 'MediaSources': sources};
    final ctx = TestContext(tester, {
      ...MusicServer(songs: 1).all(),
      'GET /Items/s1': newSong(1, extra: book),
      'POST /Items/s1/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': sources},
    });
    await ctx.start(window: window);
    await ctx.playSongs(1, extra: book);
    final start = placeAt(tester, 0.5);
    final hand = await TestMouse(ctx).hold(start);
    await hand.moveTo(Offset(start.dx, 10));
    await hand.moveTo(Offset(start.dx + 30, 10));
    expect(hint(tester), '5:00:15  1/64');
    await hand.release();
    expect(ctx.playing.log.last, 'seek ${5 * 60 * 60 + 15}');
    await ctx.finish();
  });

  testWidgets('goes for what another device plays', (tester) async {
    final playing = newDevice(item: newPlayingFilm(3));
    final ctx = TestContext(tester, {
      'GET /Sessions': [playing],
      'POST /Sessions/s2/Playing/Seek': 204,
      'GET /Items/m3': newFilm(3),
    });
    await ctx.start(window: window);
    await ctx.session.devices.choose(SessionInfoDto(playing));
    openControls(tester.state(find.byType(Navigator).first));
    await ctx.settle();
    final half = BaseItemDto(newPlayingFilm(3)).runtime! ~/ 2;
    final start = placeAt(tester, 0.5);
    final hand = await TestMouse(ctx).hold(start);
    await hand.moveTo(Offset(start.dx, 10));
    await hand.moveTo(Offset(start.dx - 40, 10));
    expect(hint(tester), contains('  1/'));
    await hand.release();

    final asked = ctx.server.to('/Sessions/s2/Playing/Seek').single.uri.queryParameters['seekPositionTicks']!;
    expect(int.parse(asked).ticks.inMilliseconds, closeTo(half.inMilliseconds - 20000, 50));
    await ctx.finish();
  });
}
