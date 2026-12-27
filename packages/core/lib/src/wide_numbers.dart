import 'dart:typed_data';

/// How many values 32 bits have.
const wordSpan = 0x100000000;

/// Whole numbers of 64 bits, also where Dart is compiled to JavaScript. There a number is exact up to 53 bits, shifts and
/// masks keep only 32 of them, and what reads all 64 at once throws. `tool/web_code.py` finds what forgets that.
extension WideNumbers on ByteData {
  /// The largest numbers come out as negative ones, as everywhere in Dart.
  int getWide(int at, [Endian endian = Endian.big]) {
    final (high, low) = endian == Endian.big ? (at, at + 4) : (at + 4, at);
    return getInt32(high, endian) * wordSpan + getUint32(low, endian);
  }
}

/// The upper and the lower 32 bits of [value].
List<int> toWords(int value) {
  final low = value % wordSpan;
  return [(value - low) ~/ wordSpan, low];
}
