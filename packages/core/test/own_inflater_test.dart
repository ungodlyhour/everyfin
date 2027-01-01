@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:core/src/own_inflater.dart';
import 'package:test/test.dart';

const _plenty = 1 << 24;

Uint8List _pack(List<int> bytes, {int level = 6, int strategy = ZLibOption.strategyDefault}) =>
    Uint8List.fromList(ZLibEncoder(raw: true, level: level, strategy: strategy).convert(bytes));

void main() {
  final sut = OwnInflater();
  final random = Random(7);
  final text = utf8.encode([for (var i = 0; i < 20000; i++) 'word${random.nextInt(3000)}'].join(' '));
  final noise = [for (var i = 0; i < 150000; i++) random.nextInt(256)];
  final lopsided = [for (var i = 0; i < 90000; i++) min(255, pow(2, random.nextDouble() * 8).floor())];

  for (final (name, bytes) in [
    ('nothing', <int>[]),
    ('a word', utf8.encode('first')),
    ('text', text),
    ('noise', noise),
    ('one letter over and over', List.filled(100000, 65)),
    ('a few letters that are there far more often', lopsided),
  ]) {
    for (final level in [0, 1, 6, 9]) {
      test('unpacks $name, packed at level $level', () async {
        expect(await sut.inflate(_pack(bytes, level: level), limit: _plenty), bytes);
      });
    }

    test('unpacks $name with the usual codes', () async {
      expect(await sut.inflate(_pack(bytes, strategy: ZLibOption.strategyFixed), limit: _plenty), bytes);
    });
  }

  test('lets the screen move between the files of a book', () async {
    final packed = _pack(text);
    final watch = Stopwatch()..start();
    var turns = 0;
    final others = Timer.periodic(Duration.zero, (_) => turns++);
    while (watch.elapsedMilliseconds < 200) {
      await sut.inflate(packed, limit: _plenty);
    }
    others.cancel();

    expect(turns, greaterThan(1));
  });

  test('stops at the limit, whatever the file holds', () async {
    for (final level in [0, 6]) {
      expect(await sut.inflate(_pack(text, level: level), limit: 1000), text.take(1000));
    }
  });

  test('gives what comes before the end of a file that was cut short', () async {
    for (final level in [0, 6]) {
      final packed = _pack(text, level: level);

      final result = await sut.inflate(Uint8List.sublistView(packed, 0, packed.length ~/ 2), limit: _plenty);

      expect(result.length, greaterThan(text.length ~/ 3));
      expect(result, text.take(result.length));
    }
  });

  test('comes to an end with what is no packed file at all', () async {
    for (var i = 0; i < 3000; i++) {
      final bytes = Uint8List.fromList([for (var at = 0; at < 60; at++) random.nextInt(256)]);

      expect((await sut.inflate(bytes, limit: 5000)).length, lessThanOrEqualTo(5000));
    }
  });
}
