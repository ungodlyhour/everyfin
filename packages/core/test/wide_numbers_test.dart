import 'dart:typed_data';

import 'package:core/src/wide_numbers.dart';
import 'package:test/test.dart';

void main() {
  group('getWide', () {
    ByteData of(List<int> bytes) => ByteData.sublistView(Uint8List.fromList(bytes));

    for (final (name, bytes, expected) in [
      ('nothing', [0, 0, 0, 0, 0, 0, 0, 0], 0),
      ('32 bits', [0, 0, 0, 0, 0xff, 0xff, 0xff, 0xff], 0xffffffff),
      ('one more than 32 bits', [0, 0, 0, 1, 0, 0, 0, 0], 0x100000000),
      ('a file of five gigabytes', [0, 0, 0, 1, 0x40, 0, 0, 7], 0x140000007),
      ('minus one', [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], -1),
      ('less than nothing', [0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xfc, 0], -1024),
    ]) {
      test('reads $name from either end', () {
        expect(of([9, ...bytes]).getWide(1), expected);
        expect(of([9, ...bytes.reversed]).getWide(1, Endian.little), expected);
      });
    }
  });

  group('toWords', () {
    for (final (value, words) in [
      (0, [0, 0]),
      (0xffffffff, [0, 0xffffffff]),
      (0x140000007, [1, 0x40000007]),
      (0x1fffffffffffff, [0x1fffff, 0xffffffff]),
      (-1, [-1, 0xffffffff]),
    ]) {
      test('takes $value apart', () => expect(toWords(value), words));
    }
  });
}
