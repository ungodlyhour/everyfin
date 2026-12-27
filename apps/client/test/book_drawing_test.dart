import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:client/screens/books/book_image.dart';
import 'package:client/screens/books/comic_page.dart';
import 'package:client/screens/books/page_look.dart';
import 'package:client/theme.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/core/test/archives.dart';
import 'books_test.dart' show newBook, openBookOf, shownPages;
import 'harness.dart';

/// A line from one corner to the other with nothing around it, 48 by 32.
const _black = {
  'png':
      'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgCAQAAAD+3TOXAAAAbklEQVRIx+3QwQ2AIBBE0R8SC6ASGqAUaqAImrA/GlkPqMFEb4yn/XOfwwPvrUjTnQcKhpE194mOndvWw+z3uWFUBcy8XQMz1kkqGMMoBCVMdBiHcRiHcRiH+UoIM6oqmKtNAzOXFTDP2nqYHzoAsnPcGvd+cjAAAAAASUVORK5CYII=',
  'webp':
      'UklGRoYAAABXRUJQVlA4THoAAAAvL8AHEF8QEWoiSVKDBynDh+TnA4jl6KtZf8OJbdtq80M+KjqebVx0ZlHNnmECJGvrqvkMr3TLlRH9FxIk2B1i3qOpqoanKU9EkvwIXYW/A1aKNbBxBUuAQLoDhXaHSrxTt9S78+/dZ+rddC7uivB819rWLdHIMc/MAA==',
  'gif':
      'R0lGODlhMAAgAPAAAAAAAAAAACH5BAEAAAAALAAAAAAwACAAAAJShI+py+0Po5z0hIpfuLmjDXodSIoYiZoSWqoQG7ovzMkNXdsLrjt8v6MBg7AhkWVM/JKGJRPgTEaNU6rwCb0+q0Nuz6sDA4vYT6uszKE/6/ajAAA7',
};
const _white = {
  'png':
      'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgCAQAAAD+3TOXAAAAbklEQVRIx+3QSw3AIBREUUKCAJRgACloQAQm8IeR20U/oU27Y7p6V8BMcpyzXiLSdOOeAkDWzCcGZ2E9TGeuKmDmugZmb5BUMAAFL4QhGozBGIzBGIzBfM3rYI6DKoK5DoIE5naRBTCPi7Yc5o82M8n8COhFajYAAAAASUVORK5CYII=',
  'webp':
      'UklGRo4AAABXRUJQVlA4TIEAAAAvL8AHEF8w//M//2oiSVKDBynDh+TnA3ACQ3CgeCgMFj42nNi2rTY/5KOi49nGRWcW1ewZJkCytq6az/BKt1wZ0X8hQYLdIeY9mqpqeJryRCTJj9BV+DtgpVgDG1ewBAikO1Bod6jEO3VLvTv/3n2m3k3n4q4Iz3etbd0SjRzzzAwA',
};

/// The same size, all of it dark blue.
const _photo =
    'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgAQMAAABuGmlfAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAADUExURQAAgErCvvoAAAAHdElNRQfqDBsPGwsMW/r0AAAAJXRFWHRkYXRlOmNyZWF0ZQAyMDI2LTEyLTI3VDE1OjI3OjExKzAwOjAwFjaSgAAAACV0RVh0ZGF0ZTptb2RpZnkAMjAyNi0xMi0yN1QxNToyNzoxMSswMDowMGdrKjwAAAAodEVYdGRhdGU6dGltZXN0YW1wADIwMjYtMTItMjdUMTU6Mjc6MTErMDA6MDAwfgvjAAAADElEQVQI12NgGN4AAADgAAGGIOGuAAAAAElFTkSuQmCC';

const _blue = Color(0xFF000080);
const _grey = Color(0xFF808080);

Future<List<int>> _draw(int width, int height, void Function(Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  final image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// Darker than most of a page, and with round corners.
Future<List<int>> _drawRound() => _draw(
  480,
  320,
  (canvas) => canvas.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 480, 320), const Radius.circular(20)),
    Paint()..color = _blue,
  ),
);

/// Black lines as thin as can be, with seven times as much room between them.
Future<List<int>> _drawThin(int width, int height) => _draw(width, height, (canvas) {
  for (var x = 0.0; x < width; x += 8) {
    canvas.drawRect(Rect.fromLTWH(x, 0, 1, height * 1.0), Paint());
  }
});

double _contrast(Color one, Color other) {
  final lights = [one.computeLuminance(), other.computeLuminance()];
  return (lights.reduce(max) + 0.05) / (lights.reduce(min) + 0.05);
}

void main() {
  Future<TestContext> openPage(WidgetTester tester, List<int> file, {String extension = 'png'}) async {
    final ctx = await openBookOf(
      tester,
      item: newBook('b1'),
      file: newNovel(
        extra: {
          'OEBPS/text/one.xhtml': '<html><body><img src="../drawn.$extension" alt="A line"/></body></html>',
          'OEBPS/drawn.$extension': file,
        },
      ),
    );
    await ctx.settlePictures();
    return ctx;
  }

  Future<void> choose(TestContext ctx, PageColours colours) async {
    ctx.session.books.preferences.colours.value = colours;
    await ctx.settle();
    await ctx.settlePictures();
  }

  /// What is drawn just beside the picture, where a ground would be.
  Future<Color> colourBeside(WidgetTester tester, TestContext ctx) {
    final picture = tester.getRect(find.byType(BookImage));
    return ctx.brightestIn(Rect.fromLTRB(picture.left - 5, picture.center.dy, picture.left - 2, picture.center.dy + 3));
  }

  for (final (name, files, line) in [
    ('black', _black, const Color(0xFF000000)),
    ('white', _white, const Color(0xFFFFFFFF)),
  ]) {
    for (final MapEntry(key: extension, value: file) in files.entries) {
      testWidgets('a $name drawing in $extension is seen in all colours', (tester) async {
        final ctx = await openPage(tester, base64Decode(file), extension: extension);
        for (final colours in PageColours.values) {
          await choose(ctx, colours);
          expect(_contrast(await colourBeside(tester, ctx), line), greaterThan(5), reason: '$colours');
        }
        await ctx.finish();
      });
    }
  }

  for (final (shape, width, height) in [('square', 512, 512), ('wide', 512, 8)]) {
    testWidgets('a $shape drawing of thin lines is seen on a dark page', (tester) async {
      final ctx = await openPage(tester, (await tester.runAsync(() => _drawThin(width, height)))!);
      for (final colours in [PageColours.dark, PageColours.light]) {
        await choose(ctx, colours);
        expect(_contrast(await colourBeside(tester, ctx), const Color(0xFF000000)), greaterThan(5), reason: '$colours');
      }
      await ctx.finish();
    });
  }

  testWidgets('a drawing that is seen on the page has no other ground', (tester) async {
    final ctx = await openPage(tester, base64Decode(_black['png']!));
    for (final colours in [PageColours.sepia, PageColours.light]) {
      await choose(ctx, colours);
      expect(await colourBeside(tester, ctx), paintsOf(colours).paper);
    }
    await ctx.finish();
  });

  testWidgets('a page of a comic that is nothing but its lines is seen on black', (tester) async {
    final ctx = await openBookOf(
      tester,
      item: newBook('c1', extension: 'cbz'),
      file: newZip({'1.png': base64Decode(_black['png']!)}),
    );
    await ctx.settlePictures();

    // As high as the screen, so that the ground is seen beside it.
    final screen = tester.getRect(find.byType(BookImage));
    final width = screen.height * 48 / 32;
    final beside = (screen.width - width) / 2 - 5;
    expect(await ctx.brightestIn(Rect.fromLTWH(beside, screen.center.dy, 3, 3)), paintsOf(PageColours.dark).ink);
    expect(await ctx.brightestIn(Rect.fromLTWH(beside - 10, screen.center.dy, 3, 3)), Palette.black);
    await ctx.finish();
  });

  for (final (way, manga) in [('left to right', 'No'), ('right to left', 'YesAndRightToLeft')]) {
    for (final (name, isFirst) in [('first', true), ('second', false)]) {
      testWidgets('the ground of the $name of two pages stops where they meet, from $way', (tester) async {
        // The other one needs none, and lets through what lies behind its edges.
        final [drawn, other] = (await tester.runAsync(
          () => Future.wait([
            _drawThin(400, 600),
            _draw(400, 600, (canvas) => canvas.drawRect(const Rect.fromLTRB(20, 20, 380, 580), Paint()..color = _grey)),
          ]),
        ))!;
        final ctx = await openBookOf(
          tester,
          item: newBook('c1', extension: 'cbz', ticks: pageTicks(1)),
          file: newZip({
            '1.png': other,
            '2.png': isFirst ? drawn : other,
            '3.png': isFirst ? other : drawn,
            'ComicInfo.xml': utf8.encode('<ComicInfo><Manga>$manga</Manga></ComicInfo>'),
          }),
          phone: const Size(1024, 768),
        );
        await ctx.settlePictures();

        expect(shownPages(tester), [1, 2]);
        final middle = tester.getRect(find.byType(ComicSpread)).center;
        final left = await ctx.brightestIn(Rect.fromLTRB(middle.dx - 7, middle.dy, middle.dx - 1, middle.dy + 3));
        final right = await ctx.brightestIn(Rect.fromLTRB(middle.dx + 1, middle.dy, middle.dx + 7, middle.dy + 3));
        final ink = paintsOf(PageColours.dark).ink;
        expect((left, right), isFirst == (manga == 'No') ? (ink, Palette.black) : (Palette.black, ink));
        await ctx.finish();
      });
    }
  }

  testWidgets('a photo has no ground, however dark it is', (tester) async {
    final round = (await tester.runAsync(_drawRound))!;
    for (final file in [base64Decode(_photo), round]) {
      final ctx = await openPage(tester, file);
      for (final colours in PageColours.values) {
        await choose(ctx, colours);
        expect(await colourBeside(tester, ctx), paintsOf(colours).paper, reason: '$colours');
      }
      await ctx.finish();
    }
  });
}
