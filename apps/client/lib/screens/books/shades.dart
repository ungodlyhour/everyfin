import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';

import 'page_look.dart';

/// What has to lie behind a picture for all of it to be seen.
class Shades {
  Shades._(this.size, this._found);

  /// Finds it out from a few points spread over the picture. The graphics chip makes those, so that not all of a large
  /// picture has to come back from it.
  static Future<Shades> of(ui.Image image) async {
    const side = PictureShades.side;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    const place = Rect.fromLTWH(0, 0, side * 1.0, side * 1.0);
    final recorder = ui.PictureRecorder();
    final paint = Paint()..filterQuality = FilterQuality.medium;
    Canvas(recorder).drawImageRect(image, Offset.zero & size, place, paint);
    final drawn = recorder.endRecording();
    final points = await drawn.toImage(side, side);
    drawn.dispose();
    try {
      final bytes = await points.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      return Shades._(size, PictureShades.read(Uint8List.sublistView(bytes!)));
    } finally {
      points.dispose();
    }
  }

  /// Of the picture as it was unpacked.
  final Size size;
  final PictureShades _found;

  /// The colour of the text, where more of the picture would be lost on a page with these [paints] than on that. Null where
  /// the page itself will do.
  Color? groundOn(PagePaints paints) =>
      _found.needsGround(paper: _codeOf(paints.paper), ink: _codeOf(paints.ink)) ? paints.ink : null;

  static int _codeOf(Color colour) => colour.toARGB32() & 0xFFFFFF;
}
