import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'harness.dart';

const raceFrame = CustomPaint(painter: _Coast(race: true));

/// An actual image for the fake server, so the cover and photo use the usual decoding and fitting.
Future<void> serveCoast(TestContext ctx) async {
  final server = ctx.servePictures();
  await ctx.tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    const _Coast().paint(Canvas(recorder), const Size(900, 600));
    final picture = recorder.endRecording();
    final image = await picture.toImage(900, 600);
    server.picture = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    image.dispose();
    picture.dispose();
  });
}

/// A test frame with a bright sky right up to its edge. A shade or a button on it is easy to spot.
class _Coast extends CustomPainter {
  const _Coast({this.race = false});
  final bool race;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final scale = size.width / 1400 > size.height / 640 ? size.width / 1400 : size.height / 640;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-700, -320);
    Paint ink(int value) => Paint()..color = Color(value);
    void box(num x, num y, num width, num height, int color) =>
        canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), width.toDouble(), height.toDouble()), ink(color));
    void shape(int color, List<Offset> points) => canvas.drawPath(Path()..addPolygon(points, true), ink(color));
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 1400, 640),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 340),
          [const Color(0xff677ab3), const Color(0xffff9d7a), const Color(0xffffd18c)],
          const [0, .68, 1],
        ),
    );
    canvas.drawCircle(const Offset(834, 202), 94, ink(0xffffefbd));
    shape(0xff965b76, const [
      Offset(0, 66),
      Offset(215, 184),
      Offset(284, 162),
      Offset(574, 262),
      Offset(647, 231),
      Offset(805, 280),
      Offset(1176, 149),
      Offset(1229, 157),
      Offset(1400, 42),
      Offset(1400, 348),
      Offset(0, 348),
    ]);
    shape(0xff4f4869, const [
      Offset(0, 200),
      Offset(300, 238),
      Offset(562, 310),
      Offset(1000, 276),
      Offset(1190, 204),
      Offset(1400, 186),
      Offset(1400, 366),
      Offset(0, 366),
    ]);
    box(0, 320, 1400, 320, 0xff307585);
    for (var i = 0; i < 32; i++) {
      box(800 - i * 2 + (i * 71 % 108), 322 + i * 10, 24 + i * 2, 4, 0xffffcf91);
      box((i * 521 % 1300).toDouble(), 332 + i * 10, 122, 4, 0xff54959c);
    }
    shape(0xff263552, const [Offset(0, 170), Offset(278, 304), Offset(490, 345), Offset(0, 364)]);
    shape(0xff182d40, const [Offset(1400, 214), Offset(1082, 343), Offset(965, 368), Offset(1400, 450)]);
    if (race) {
      box(0, 375, 1400, 265, 0xff404357);
      box(0, 362, 1400, 10, 0xfffcdbbd);
      box(0, 387, 1400, 6, 0xffc65345);
      box(0, 524, 1400, 8, 0xfff4cfb2);
      for (var i = 0; i < 16; i++) box(i * 94, 548, 86, 24, i.isEven ? 0xffe35744 : 0xfff4cfb2);
      canvas.drawOval(const Rect.fromLTWH(440, 476, 560, 37), ink(0xff25263b));
      box(464, 344, 102, 18, 0xff161f35);
      box(485, 352, 22, 83, 0xff192336);
      box(499, 457, 473, 22, 0xff172036);
      shape(0xffe93233, const [
        Offset(478, 402),
        Offset(625, 362),
        Offset(668, 402),
        Offset(738, 402),
        Offset(759, 389),
        Offset(950, 451),
        Offset(952, 470),
        Offset(520, 467),
      ]);
      shape(0xffffb44e, const [Offset(562, 418), Offset(867, 440), Offset(654, 440)]);
      canvas.drawCircle(const Offset(703, 389), 21, ink(0xff192339));
      box(704, 383, 21, 9, 0xfff9bd60);
      for (final tyre in [const Offset(565, 445), const Offset(868, 445)]) {
        for (final (radius, color) in [
          (58.0, 0xff101828),
          (42.0, 0xffe66a33),
          (38.0, 0xff273147),
          (14.0, 0xff101828),
        ]) {
          canvas.drawCircle(tyre, radius, ink(color));
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Coast oldDelegate) => oldDelegate.race != race;
}
