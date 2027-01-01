import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:test/test.dart';

const _black = 0x000000;
const _white = 0xFFFFFF;

/// A picture with so much of [colour] on nothing at all.
PictureShades _draw(int colour, {required double share}) {
  const count = PictureShades.side * PictureShades.side;
  final pixels = Uint8List(count * 4);
  for (var i = 0; i < count * share; i++) {
    pixels.setAll(i * 4, [colour >> 16, colour >> 8 & 0xff, colour & 0xff, 0xff]);
  }
  return PictureShades.read(pixels);
}

void main() {
  test('lines that would be lost on the page need a ground', () {
    final sut = _draw(_black, share: 0.1);

    expect(sut.needsGround(paper: _black, ink: _white), isTrue);
    expect(sut.needsGround(paper: _white, ink: _black), isFalse);
  });

  test('a photo needs none, however dark it is', () {
    final sut = _draw(0x000020, share: 0.97);

    expect(sut.isWhole, isTrue);
    expect(sut.needsGround(paper: _black, ink: _white), isFalse);
  });
}
