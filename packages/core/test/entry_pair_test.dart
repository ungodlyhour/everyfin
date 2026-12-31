@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  group('EntryPair', () {
    test('is what others make of the same halves', () {
      final example = jsonDecode(File('../../conformance/letter.json').readAsStringSync()) as Map<String, Object?>;
      final {'ofPhone': ofPhone, 'ofDevice': ofDevice, 'promise': promise, 'number': number, 'key': key} =
          (example['pair']! as Map).cast<String, String>();
      final code = LetterKey.tryParse(example['key']! as String)!;
      final half = LetterKey.tryParse(ofPhone)!.bytes;

      final sut = EntryPair(code, ofPhone: half, ofDevice: LetterKey.tryParse(ofDevice)!.bytes);

      expect(EntryPair.promise(code, half), promise);
      expect((sut.number, '${sut.key}'), (number, key));
    });

    test('has another number and another key with another half of either, or another code', () {
      final code = LetterKey.random();
      final (one, other) = (LetterKey.draw(), LetterKey.draw());
      final pairs = [
        for (final (code, ofPhone, ofDevice) in [
          (code, one, one),
          (code, one, other),
          (code, other, one),
          (LetterKey.random(), one, one),
        ])
          EntryPair(code, ofPhone: ofPhone, ofDevice: ofDevice),
      ];

      expect({for (final pair in pairs) '${pair.key}'}, hasLength(pairs.length));
      expect({for (final pair in pairs) pair.number}, hasLength(greaterThan(2)));
    });

    test('always has four digits', () {
      final code = LetterKey.random();

      for (var i = 0; i < 200; i++) {
        final pair = EntryPair(code, ofPhone: LetterKey.draw(), ofDevice: LetterKey.draw());
        expect(pair.number, matches(RegExp(r'^\d{4}$')));
      }
    });
  });
}
