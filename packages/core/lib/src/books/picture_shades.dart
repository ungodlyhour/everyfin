import 'dart:math';
import 'dart:typed_data';

/// How dark and how light the parts of a picture are that hide what lies behind them.
class PictureShades {
  PictureShades._(this._weights, {required this.isWhole});

  /// Finds it out from [pixels] spread over the picture, [side] by [side], with red, green, blue and how much they cover.
  factory PictureShades.read(Uint8List pixels) {
    final weights = List.filled(_steps, 0);
    var hidden = 0;
    for (var at = 0; at < pixels.length; at += 4) {
      final light = (pixels[at] * 54 + pixels[at + 1] * 183 + pixels[at + 2] * 19) >> 8;
      final cover = pixels[at + 3];
      weights[light * _steps >> 8] += cover;
      hidden += cover;
    }
    return PictureShades._(weights, isWhole: hidden >= side * side * 255 * _whole);
  }

  /// Enough to tell a drawing from a photo. Each should be the mean of what lies around it, or else thin lines could all
  /// lie between them.
  static const side = 64;
  static const _steps = 16;

  /// Round corners and a soft edge are no reason for a ground.
  static const _whole = 0.95;

  /// Less than this between two colours, and hardly anybody sees the one on the other.
  static const _leastContrast = 2;

  final List<int> _weights;

  /// Whether next to nothing behind it can be seen.
  final bool isWhole;

  /// Whether more of the picture would be lost on the [paper] of a page than on its [ink]. Both as `0xRRGGBB`.
  bool needsGround({required int paper, required int ink}) => !isWhole && _countLost(paper) > _countLost(ink);

  int _countLost(int ground) {
    final behind = _lightOf(ground);
    var lost = 0;
    for (final (step, weight) in _weights.indexed) {
      final light = pow((step + 0.5) / _steps, 2.2);
      if ((max(light, behind) + 0.05) / (min(light, behind) + 0.05) < _leastContrast) {
        lost += weight;
      }
    }
    return lost;
  }

  /// As eyes see it, from 0 to 1.
  static double _lightOf(int colour) {
    double part(int shift) {
      final value = (colour >> shift & 0xff) / 255;
      return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0);
  }
}
