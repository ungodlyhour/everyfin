import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:client/screens/player/seek_bubble.dart';
import 'package:client/screens/player/seek_preview.dart';
import 'package:client/screens/player/timeline.dart';
import 'package:client/screens/player_screen.dart';
import 'package:core/core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import 'harness.dart';
import 'held_key.dart';

const _length = Duration(minutes: 10);

/// Four pictures on a sheet, each for as long as one press on right.
const _film = <String, Object?>{
  'Id': 'night',
  'Name': 'Night drive',
  'Type': 'Movie',
  'MediaType': 'Video',
  'RunTimeTicks': 6000000000,
  'Trickplay': {
    'night': {
      '320': {'Width': 320, 'Height': 180, 'TileWidth': 2, 'TileHeight': 2, 'ThumbnailCount': 20, 'Interval': 30000},
    },
  },
  'MediaSources': [
    {
      'Id': 'night',
      'Container': 'mkv',
      'RunTimeTicks': 6000000000,
      'SupportsDirectPlay': true,
      'MediaStreams': <Object>[],
    },
  ],
};

/// What comes after it by itself. It has no such pictures.
final _next = {..._film, 'Id': 'day', 'Name': 'Day drive'}..remove('Trickplay');

/// A grey sheet as large as the server says, in the plainest format there is.
Uint8List _drawSheet() {
  const head = 54;
  const size = head + 640 * 360 * 3;
  final words = ByteData(head)
    ..setUint32(2, size, Endian.little)
    ..setUint32(10, head, Endian.little)
    ..setUint32(14, head - 14, Endian.little)
    ..setInt32(18, 640, Endian.little)
    ..setInt32(22, 360, Endian.little)
    ..setUint16(26, 1, Endian.little)
    ..setUint16(28, 24, Endian.little);
  return Uint8List(size)
    ..fillRange(head, size, 128)
    ..setAll(0, words.buffer.asUint8List())
    ..setAll(0, 'BM'.codeUnits);
}

void main() {
  const right = LogicalKeyboardKey.arrowRight;
  const left = LogicalKeyboardKey.arrowLeft;
  const select = LogicalKeyboardKey.select;
  late PictureServer pictures;

  Future<TestContext> play(WidgetTester tester, {Duration from = Duration.zero}) async {
    expect(_length.inTicks, _film['RunTimeTicks']);
    final ctx = TestContext(tester, {
      for (final id in ['night', 'day'])
        'POST /Items/$id/PlaybackInfo': {'PlaySessionId': 'p', 'MediaSources': _film['MediaSources']},
      'GET /Items/day': _next,
    });
    pictures = ctx.servePictures()..picture = _drawSheet();
    await ctx.start();
    await ctx.play(_film, from: from);
    return ctx;
  }

  /// Moves the mark, and leaves it there.
  Future<void> move(TestContext ctx, LogicalKeyboardKey key) async {
    await ctx.tester.sendKeyEvent(key);
    await ctx.tester.pump();
    await ctx.settlePictures();
  }

  List<String> sheets() => [
    for (final request in pictures.requests)
      if (request.path.contains('/Trickplay/')) request.pathSegments.last,
  ];

  /// How the picture on screen was drawn, or null while there is none.
  CustomPainter? drawn(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.descendant(of: find.byType(SeekPreviewImage), matching: find.byType(CustomPaint)))
      .firstOrNull
      ?.painter;

  testWidgets('fetches the next sheet once half of one is behind, the way the mark goes', (tester) async {
    final ctx = await play(tester);

    await move(ctx, right);
    expect(sheets(), ['0.jpg']);
    await move(ctx, right);
    expect(sheets(), ['0.jpg', '1.jpg']);
    for (var i = 0; i < 2; i++) {
      await move(ctx, right);
    }

    expect(sheets(), ['0.jpg', '1.jpg'], reason: 'the mark is early on the second');
    await ctx.finish();
  });

  testWidgets('keeps the last picture until the next sheet is there', (tester) async {
    final ctx = await play(tester);
    await move(ctx, right);
    final before = drawn(tester);
    expect(before, isNotNull);

    pictures.isSilent = true;
    for (var i = 0; i < 4; i++) {
      await move(ctx, right);
    }
    final kept = drawn(tester)!;
    expect(find.text('2:30'), findsWidgets);
    expect(kept.shouldRepaint(before!), isTrue, reason: 'the last one of the sheet, not the first');

    pictures.isSilent = false;
    await move(ctx, right);
    expect(drawn(tester)!.shouldRepaint(kept), isFalse, reason: 'still on its way');
    for (var i = 0; i < 10; i++) {
      await move(ctx, left);
    }
    expect(drawn(tester)!.shouldRepaint(kept), isTrue, reason: 'back on the first sheet');
    await ctx.finish();
  });

  testWidgets('comes from the other address of the server when the one in use falls silent', (tester) async {
    final ctx = await play(tester);
    await ctx.addAddress('https://films.example.org', silentHost: () => pictures.silentHost);
    pictures.silentHost = 'server';

    await move(ctx, right);
    expect(drawn(tester), isNull);
    // Without another press the video goes to the place, and there is nothing to preview any more.
    for (final key in [right, left, right, left]) {
      await ctx.settle((addressDoubtDelay + sureAddressHeadStart) ~/ 4);
      await move(ctx, key);
    }

    expect(drawn(tester), isNotNull);
    await ctx.finish();
  });

  testWidgets('shows none rather than one of another place', (tester) async {
    final ctx = await play(tester);
    await move(ctx, right);
    pictures.isDown = true;

    for (var i = 0; i < 4; i++) {
      await move(ctx, right);
    }

    expect(find.byType(SeekPreviewImage), findsOneWidget);
    expect(drawn(tester), isNull);
    await ctx.finish();
  });

  testWidgets('that fails after its place is gone is only noted', (tester) async {
    final ctx = await play(tester);
    final late = pictures.hold = Completer();
    await move(ctx, right);
    expect(sheets(), ['0.jpg']);

    await ctx.press([LogicalKeyboardKey.mediaStop]);
    await ctx.settle();
    expect(find.byType(SeekPreviewImage), findsNothing);
    late.completeError(const SocketException('The line is gone'));
    await ctx.settlePictures();

    expect(tester.takeException(), isNull);
    await ctx.finish();
  });

  /// Which sheet the picture on screen is from, and how wide that is.
  (int sheet, int width)? shown(WidgetTester tester) {
    final painter = drawn(tester) as dynamic;
    return painter == null ? null : (painter.preview.sheet as int, painter.sheet.width as int);
  }

  testWidgets('is there at half its width first, which takes half the time, and sharp after that', (tester) async {
    final ctx = await play(tester);
    final widths = <int?>[];
    await tester.sendKeyEvent(right);
    for (var i = 0; i < 12; i++) {
      await tester.pump();
      widths.add(shown(tester)?.$2);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    }

    expect(widths.nonNulls.toSet(), [320, 640]);
    expect(sheets(), ['0.jpg'], reason: 'both are read from the same');
    await ctx.finish();
  });

  group('before anybody needs it', () {
    /// Is at 5:00 on the third sheet, with that much waiting in the player, and without controls.
    Future<TestContext> watch(WidgetTester tester, {required int buffered, int seconds = 8}) async {
      final ctx = await play(tester, from: const Duration(minutes: 5));
      ctx.platform.player.sessions.last.arrival = Arrival(received: 1000000, buffered: Duration(seconds: buffered));
      await ctx.settle(Duration(seconds: seconds));
      return ctx;
    }

    testWidgets('the sheet of this place is fetched as the controls come, and so the first press has its picture', (
      tester,
    ) async {
      final ctx = await watch(tester, buffered: 20);
      expect(find.byType(SeekBubble), findsNothing);
      expect(sheets(), isEmpty);

      await ctx.press([select]);
      await ctx.settlePictures();
      expect(sheets(), ['2.jpg']);
      await tester.sendKeyEvent(right);
      await tester.pump();

      expect(shown(tester), (2, 320));
      await ctx.finish();
    });

    testWidgets('nothing is fetched for a pause on a line that hardly carries the video', (tester) async {
      final ctx = await watch(tester, buffered: 4);

      await ctx.press([LogicalKeyboardKey.mediaPause]);
      await ctx.settle(const Duration(seconds: 5));
      expect(sheets(), isEmpty);

      await move(ctx, right);
      expect(sheets(), contains('2.jpg'), reason: 'now somebody looks');
      await ctx.finish();
    });

    testWidgets('nothing is fetched while a video begins', (tester) async {
      final ctx = await watch(tester, buffered: 20, seconds: 2);
      expect(find.byType(Timeline), findsOneWidget);

      expect(sheets(), isEmpty);
      await ctx.finish();
    });

    testWidgets('the sheet of another place waits until the video has enough there, also in a pause', (tester) async {
      final ctx = await watch(tester, buffered: 20);
      await ctx.press([LogicalKeyboardKey.mediaPause]);
      await ctx.settle(const Duration(seconds: 2));
      expect(sheets(), ['2.jpg']);
      final player = ctx.platform.player.sessions.last
        ..arrival = const Arrival(received: 1000000, buffered: Duration.zero);

      unawaited(ctx.session.player.seekTo(const Duration(minutes: 9)));
      await ctx.settle(const Duration(seconds: 3));
      expect(sheets(), ['2.jpg']);

      player.arrival = const Arrival(received: 1000000, buffered: Duration(seconds: 20));
      await ctx.settle(const Duration(seconds: 2));
      expect(sheets(), ['2.jpg', '4.jpg']);
      await ctx.finish();
    });

    testWidgets('no more than that sheet is fetched, however long the controls stay', (tester) async {
      final ctx = await watch(tester, buffered: 20);

      await ctx.press([LogicalKeyboardKey.mediaPause]);
      await ctx.settle(const Duration(seconds: 20));

      expect(sheets(), ['2.jpg']);
      await ctx.finish();
    });
  });

  group('while a key is held', () {
    Duration place(WidgetTester tester) => tester.widget<SeekPreviewImage>(find.byType(SeekPreviewImage)).position;

    testWidgets('asks for one sheet at a time, and then for the one that the mark is on', (tester) async {
      final ctx = await play(tester);
      final slow = pictures.hold = Completer();
      await holdDown(ctx, right, const Duration(seconds: 3));
      expect(place(tester), greaterThan(const Duration(minutes: 4)));
      expect(sheets(), ['0.jpg']);

      pictures.hold = null;
      slow.complete();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump();
      expect(sheets().take(2), ['0.jpg', '${place(tester).inMinutes ~/ 2}.jpg']);

      await tester.sendKeyUpEvent(right);
      await ctx.finish();
    });

    testWidgets('has the next sheet unpacked before the mark gets there, both at half their width', (tester) async {
      final ctx = await play(tester);
      final seen = <(int sheet, int width)>{};
      final late = <Duration>[];
      Future<void> pass(int milliseconds) async {
        for (var i = 0; i < milliseconds ~/ 50; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          // Unpacking goes by another clock.
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          final now = shown(tester);
          now == null ? null : seen.add(now);
          if (now != null && now.$1 != place(tester).inSeconds ~/ 120) {
            late.add(place(tester));
          }
        }
      }

      await tester.sendKeyDownEvent(right);
      await pass(400);
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyRepeatEvent(right);
        await pass(100);
      }

      expect(place(tester), greaterThan(const Duration(minutes: 4)));
      expect(seen.where((one) => one.$1 > 0).map((one) => one.$2).toSet(), {320});
      expect(late, isEmpty);

      await tester.sendKeyUpEvent(right);
      await tester.pump();
      await ctx.settlePictures();
      expect(shown(tester)!.$2, 640, reason: 'sharp where it stands');
      await ctx.finish();
    });

    testWidgets('goes on also when the mark came back to a sheet while another was on its way', (tester) async {
      final ctx = await play(tester);
      await move(ctx, right);
      final late = pictures.hold = Completer();
      for (final key in [right, right, right, for (var i = 0; i < 10; i++) left]) {
        await move(ctx, key);
      }
      expect(sheets(), ['0.jpg', '1.jpg']);
      pictures.hold = null;
      late.complete();
      await ctx.settlePictures();

      await tester.sendKeyDownEvent(right);
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyRepeatEvent(right);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      }

      expect(place(tester), greaterThan(const Duration(minutes: 4)));
      expect(shown(tester)!.$1, place(tester).inMinutes ~/ 2);
      await tester.sendKeyUpEvent(right);
      await ctx.finish();
    });

    testWidgets('and then let go, asks at once for the place where the mark stands', (tester) async {
      final ctx = await play(tester);
      final slow = pictures.hold = Completer();
      await holdDown(ctx, right, const Duration(seconds: 3));
      await tester.sendKeyUpEvent(right);
      await tester.pump();
      expect(sheets(), ['0.jpg', '${place(tester).inMinutes ~/ 2}.jpg']);

      pictures.hold = null;
      slow.complete();
      await ctx.settlePictures();
      expect(drawn(tester), isNotNull);
      await ctx.finish();
    });

    testWidgets('has the pictures of the next steps from the same sheet, and asks for nothing', (tester) async {
      final ctx = await play(tester);
      await holdDown(ctx, right, const Duration(milliseconds: 1500));
      await ctx.settlePictures();
      await tester.sendKeyUpEvent(right);
      await tester.pump();
      await ctx.settlePictures();
      final asked = sheets().toSet();
      expect(find.byType(SeekStep), findsNWidgets(2));
      await move(ctx, left);
      await move(ctx, right);

      expect(sheets().toSet(), asked);
      await ctx.finish();
    });
  });

  group('of what a video took', () {
    late Set<ui.Image> handles;

    /// How often something was unpacked, also what is gone by now.
    late int times;

    /// Whoever shows a picture has a handle of its own, and they all lead to the same.
    List<ui.Image> unpacked() => [
      for (final (index, image) in handles.indexed)
        if (!handles.take(index).any(image.isCloneOf)) image,
    ];

    /// Counts what is unpacked from here on, and still there.
    void count() {
      handles = {};
      times = 0;
      final (created, disposed) = (ui.Image.onCreate, ui.Image.onDispose);
      ui.Image.onCreate = (image) {
        times += handles.any(image.isCloneOf) ? 0 : 1;
        handles.add(image);
      };
      ui.Image.onDispose = handles.remove;
      addTearDown(() {
        ui.Image.onCreate = created;
        ui.Image.onDispose = disposed;
      });
    }

    Future<void> leave(TestContext ctx) async {
      await ctx.tester.sendKeyEvent(LogicalKeyboardKey.mediaStop);
      await ctx.settle();
      await ctx.settlePictures();
      expect(find.byType(PlayerScreen), findsNothing);
    }

    testWidgets('there is one sheet unpacked at a time, however far the mark goes', (tester) async {
      final ctx = await play(tester);
      count();

      for (var i = 0; i < 12; i++) {
        await move(ctx, right);
        expect(unpacked(), hasLength(1), reason: 'after press ${i + 1}');
      }

      expect(sheets().toSet().length, greaterThan(3));
      await ctx.finish();
    });

    testWidgets('nothing is left once it was left', (tester) async {
      final ctx = await play(tester);
      count();
      await move(ctx, right);
      await move(ctx, right);
      expect(unpacked(), isNotEmpty);

      await leave(ctx);

      expect(unpacked(), isEmpty);
      expect(PaintingBinding.instance.imageCache.currentSize, 0, reason: 'the pages behind it need the room');
      await ctx.finish();
    });

    testWidgets('a sheet that comes after it was left is not unpacked', (tester) async {
      final ctx = await play(tester);
      final late = pictures.hold = Completer();
      count();
      await move(ctx, right);
      expect(sheets(), ['0.jpg']);

      await leave(ctx);
      late.complete();
      await ctx.settlePictures();

      expect(times, 0);
      await ctx.finish();
    });

    testWidgets('there are two sheets unpacked while a key runs over them, and one after that', (tester) async {
      final ctx = await play(tester);
      count();

      await tester.sendKeyDownEvent(right);
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 30; i++) {
        await tester.sendKeyRepeatEvent(right);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        expect(unpacked().length, lessThanOrEqualTo(2));
      }
      await tester.sendKeyUpEvent(right);
      await tester.pump();
      await ctx.settlePictures();

      expect(unpacked(), hasLength(1));
      await ctx.finish();
    });

    testWidgets('the next sheet goes when the key is let go before the mark is there', (tester) async {
      final ctx = await play(tester);
      count();
      await move(ctx, right);
      expect(unpacked(), hasLength(1));

      await tester.sendKeyDownEvent(right);
      await tester.pump(const Duration(milliseconds: 400));
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(right);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      }
      expect(unpacked(), hasLength(2));
      await tester.sendKeyUpEvent(right);
      await tester.pump();

      expect(unpacked(), hasLength(1));
      await ctx.finish();
    });

    testWidgets(
      'a sheet is unpacked once at each width, however often the mark came back to it while it was on its way',
      (tester) async {
        final ctx = await play(tester);
        final late = pictures.hold = Completer();
        count();
        for (final key in [right, right, right, right, left, right, left, left, left]) {
          await move(ctx, key);
        }
        expect(find.text('1:50'), findsWidgets, reason: 'on the first sheet');
        expect(sheets(), ['0.jpg', '1.jpg']);

        late.complete();
        await ctx.settlePictures();

        expect(times, 2);
        expect(drawn(tester), isNotNull);
        await ctx.finish();
      },
    );

    testWidgets('nothing is left once the next one follows', (tester) async {
      final ctx = await play(tester);
      ctx.session.player.queue.add([BaseItemDto(_next)]);
      count();
      await move(ctx, right);
      expect(unpacked(), hasLength(1));

      await ctx.press([LogicalKeyboardKey.mediaTrackNext]);
      await ctx.settle();

      expect(ctx.session.player.playback.state.value.item?.id, 'day');
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(unpacked(), isEmpty);
      await ctx.finish();
    });

    testWidgets('a sheet that comes as the next one follows does not stay', (tester) async {
      final ctx = await play(tester);
      ctx.session.player.queue.add([BaseItemDto(_next)]);
      final late = pictures.hold = Completer();
      count();
      await move(ctx, right);

      // Its place is on screen until the next frame.
      unawaited(ctx.session.player.next());
      late.complete();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      expect(find.byType(SeekPreviewImage), findsOneWidget);
      await ctx.settle();

      expect(unpacked(), isEmpty);
      await ctx.finish();
    });
  });
}
