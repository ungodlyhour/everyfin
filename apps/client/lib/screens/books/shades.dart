import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'page_look.dart';

/// How dark and how light the parts of a picture are that hide what lies behind them.
class Shades {
  Shades._(this.size, this._weights, {required this.isWhole});

  /// Finds it out from a few points spread over the picture. The graphics chip makes those, so that not all of a large
  /// picture has to come back from it.
  static Future<Shades> of(ui.Image image) async {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    const place = Rect.fromLTWH(0, 0, _side * 1.0, _side * 1.0);
    final recorder = ui.PictureRecorder();
    // Each point is the mean of what lies around it. Otherwise thin lines could all lie between the points.
    final paint = Paint()..filterQuality = FilterQuality.medium;
    Canvas(recorder).drawImageRect(image, Offset.zero & size, place, paint);
    final drawn = recorder.endRecording();
    final points = await drawn.toImage(_side, _side);
    drawn.dispose();
    try {
      final bytes = await points.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      return Shades._read(size, Uint8List.sublistView(bytes!));
    } finally {
      points.dispose();
    }
  }

  factory Shades._read(Size size, Uint8List pixels) {
    final weights = List.filled(_steps, 0);
    var hidden = 0;
    for (var at = 0; at < pixels.length; at += 4) {
      final light = (pixels[at] * 54 + pixels[at + 1] * 183 + pixels[at + 2] * 19) >> 8;
      final cover = pixels[at + 3];
      weights[light * _steps >> 8] += cover;
      hidden += cover;
    }
    return Shades._(size, weights, isWhole: hidden >= _side * _side * 255 * _whole);
  }

  static const _side = 64;
  static const _steps = 16;

  /// Round corners and a soft edge are no reason for a ground.
  static const _whole = 0.95;

  /// Less than this between two colours, and hardly anybody sees the one on the other.
  static const _leastContrast = 2;

  /// Of the picture as it was unpacked.
  final Size size;
  final List<int> _weights;

  /// Whether next to nothing behind it can be seen.
  final bool isWhole;

  /// What has to lie under it on a page with these [paints]: the colour of the text, where more of the picture would be
  /// lost on the page than on that. Null where the page itself will do.
  Color? groundOn(PagePaints paints) =>
      !isWhole && _countLost(paints.paper) > _countLost(paints.ink) ? paints.ink : null;

  int _countLost(Color ground) {
    final behind = ground.computeLuminance();
    var lost = 0;
    for (final (step, weight) in _weights.indexed) {
      final light = pow((step + 0.5) / _steps, 2.2);
      if ((max(light, behind) + 0.05) / (min(light, behind) + 0.05) < _leastContrast) {
        lost += weight;
      }
    }
    return lost;
  }
}
