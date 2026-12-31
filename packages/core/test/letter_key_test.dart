@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:test/test.dart';

void main() {
  group('LetterKey', () {
    test('reads what others write in the same way', () {
      final example = jsonDecode(File('../../conformance/letter.json').readAsStringSync()) as Map<String, Object?>;
      final sut = LetterKey.tryParse(example['key']! as String)!;

      expect(sut.name, example['name']);
      expect(sut.back.name, example['back']);
      expect(sut.open(base64Decode(example['letter']! as String)), example['text']);
      expect('$sut', example['key']);
    });

    for (final text in ['', 'a', 'Zoë' * 300, 'a' * 1024, '{"a": "b"}']) {
      test('gives back a text of ${text.length} signs, and hides how long it is', () {
        final sut = LetterKey.random();

        final letter = sut.seal(text);

        expect(sut.open(letter), text);
        expect((letter.length - 48) % 1024, 0);
      });
    }

    test('writes the same text another way each time', () {
      final sut = LetterKey.random();

      expect(sut.seal('a'), isNot(sut.seal('a')));
    });

    test('reads nothing that somebody has changed, cut or written with another key', () {
      final sut = LetterKey.random();
      final letter = sut.seal('a');

      for (final place in [0, 16, 500, letter.length - 1]) {
        expect(sut.open(sut.seal('a')..[place] ^= 1), isNull);
      }
      expect(sut.open(letter.sublist(0, letter.length - 1)), isNull);
      expect(sut.open(letter.sublist(0, 10)), isNull);
      expect(sut.open(LetterKey.random().seal('a')), isNull);
    });

    test('is no key where it is too short, too long or something else', () {
      for (final text in ['', 'AAAA', '${LetterKey.random()}AAAA', 'not a key at all!']) {
        expect(LetterKey.tryParse(text), isNull);
      }
    });
  });
}
