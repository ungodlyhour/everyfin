import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:test/test.dart';

import 'archives.dart';

void main() {
  group('readPictureSize', () {
    List<int> jpeg(List<int> segments) => [
      0xff,
      0xd8,
      ...segments,
      0xff,
      0xc0,
      0,
      17,
      8,
      0x01,
      0x90,
      0x02,
      0x58,
      3,
      0,
      0,
      0,
      0,
    ];
    List<int> turned(int orientation) => [
      0xff,
      0xe1,
      0,
      34,
      0x45,
      0x78,
      0x69,
      0x66,
      0,
      0,
      0x4d,
      0x4d,
      0,
      42,
      0,
      0,
      0,
      8,
      0,
      1,
      0x01,
      0x12,
      0,
      3,
      0,
      0,
      0,
      1,
      0,
      orientation,
      0,
      0,
      0,
      0,
      0,
      0,
    ]; //

    for (final (name, bytes, size) in <(String, List<int>, PictureSize?)>[
      ('png', newPicture(600, 400), (width: 600, height: 400)),
      ('gif', [0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x58, 0x02, 0x90, 0x01], (width: 600, height: 400)),
      ('jpeg', jpeg(const []), (width: 600, height: 400)),
      ('upright jpeg', jpeg(turned(3)), (width: 600, height: 400)),
      ('jpeg taken sideways', jpeg(turned(6)), (width: 400, height: 600)),
      (
        'webp',
        [
          ...ascii.encode('RIFF'),
          0,
          0,
          0,
          0,
          ...ascii.encode('WEBPVP8X'),
          10,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0x57,
          0x02,
          0,
          0x8f,
          0x01,
          0,
        ],
        (width: 600, height: 400),
      ),
      ('text', utf8.encode('<html>'), null),
      ('nothing', const [], null),
      ('jpeg that ends early', const [0xff, 0xd8, 0xff, 0xe0, 0, 16, 1], null),
    ]) {
      test('of a $name', () => expect(readPictureSize(Uint8List.fromList(bytes)), size));
    }

    test('never fails on broken pictures', () {
      final random = Random(4);
      final starts = [
        jpeg(turned(6)),
        newPicture(9, 9),
        ascii.encode('RIFF0000WEBPVP8L'),
        ascii.encode('BM'),
        ascii.encode('GIF89a'),
      ];
      for (var round = 0; round < 5000; round++) {
        final bytes = Uint8List.fromList([
          ...starts[round % starts.length].take(4 + random.nextInt(40)),
          for (var i = 0; i < random.nextInt(60); i++) random.nextInt(256),
        ]);
        readPictureSize(bytes);
      }
    });
  });

  group('isSeeThrough', () {
    // A line from one corner to the other, 48 by 32, or all of it in one colour.
    for (final (name, file, isSo) in [
      (
        'drawing as PNG',
        'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgCAQAAAD+3TOXAAAAbklEQVRIx+3QwQ2AIBBE0R8SC6ASGqAUaqAImrA/GlkPqMFEb4yn/XOfwwPvrUjTnQcKhpE194mOndvWw+z3uWFUBcy8XQMz1kkqGMMoBCVMdBiHcRiHcRiH+UoIM6oqmKtNAzOXFTDP2nqYHzoAsnPcGvd+cjAAAAAASUVORK5CYII=',
        true,
      ),
      (
        'PNG with a list of colours',
        'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgAQMAAABuGmlfAAAABlBMVEX///8AAABVwtN+AAAAAXRSTlMAQObYZgAAAC1JREFUeNpjOMAABgkQSgJC8UAoZgjF2ICixgBFDRuqmgMoaiRQ1ECNY6CnlQDF0wf5nFBqdgAAAABJRU5ErkJggg==',
        true,
      ),
      (
        'WebP that keeps everything',
        'UklGRoYAAABXRUJQVlA4THoAAAAvL8AHEF8QEWoiSVKDBynDh+TnA4jl6KtZf8OJbdtq80M+KjqebVx0ZlHNnmECJGvrqvkMr3TLlRH9FxIk2B1i3qOpqoanKU9EkvwIXYW/A1aKNbBxBUuAQLoDhXaHSrxTt9S78+/dZ+rddC7uivB819rWLdHIMc/MAA==',
        true,
      ),
      (
        'WebP that leaves something out',
        'UklGRsQAAABXRUJQVlA4WAoAAAAQAAAALwAAHwAAQUxQSHYAAAABX6AmkiQ1eJAyfEh+PiICiOXoq1l/w4lt22rzQz4qOp5tXHRmUc2eYQIka+uq+QyvdMuVEf0XEiTYHWLeo6mqhqcpT0SS/Ahdhb8DVoo1sHEFS4BAugOFdodKvFO31Lvz791n6t10Lu6K8HzX2tYt0cgxz8wAVlA4ICgAAADwAgCdASowACAAPrVYpk6nJSOiJWgA4BaJaQAAKUNt8AD+9eSwYAAA',
        true,
      ),
      (
        'GIF',
        'R0lGODlhMAAgAPAAAAAAAAAAACH5BAEAAAAALAAAAAAwACAAAAJShI+py+0Po5z0hIpfuLmjDXodSIoYiZoSWqoQG7ovzMkNXdsLrjt8v6MBg7AhkWVM/JKGJRPgTEaNU6rwCb0+q0Nuz6sDA4vYT6uszKE/6/ajAAA7',
        true,
      ),
      (
        'PNG that covers all',
        'iVBORw0KGgoAAAANSUhEUgAAADAAAAAgAQMAAABuGmlfAAAAIGNIUk0AAHomAACAhAAA+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAADUExURQAAgErCvvoAAAAHdElNRQfqDBsPGwsMW/r0AAAAJXRFWHRkYXRlOmNyZWF0ZQAyMDI2LTEyLTI3VDE1OjI3OjExKzAwOjAwFjaSgAAAACV0RVh0ZGF0ZTptb2RpZnkAMjAyNi0xMi0yN1QxNToyNzoxMSswMDowMGdrKjwAAAAodEVYdGRhdGU6dGltZXN0YW1wADIwMjYtMTItMjdUMTU6Mjc6MTErMDA6MDAwfgvjAAAADElEQVQI12NgGN4AAADgAAGGIOGuAAAAAElFTkSuQmCC',
        false,
      ),
      (
        'WebP that covers all',
        'UklGRkgAAABXRUJQVlA4IDwAAAAwAwCdASowACAAPrVYpk6nJSOiJWgA4BaJZwDDNA8KnQ4AAP7z32f/BBf0Of1t48IjDPYrYmgEDoUAAAA=',
        false,
      ),
      (
        'GIF that covers all',
        'R0lGODlhMAAgAPAAAAAAgAAAACH5BAAAAAAALAAAAAAwACAAAAImhI+py+0Po5y02ouz3rz7D4biSJbmiabqyrbuC8fyTNf2jef6XQAAOw==',
        false,
      ),
    ]) {
      test('of a $name', () => expect(isSeeThrough(base64Decode(file)), isSo));
    }

    test('not of a photo, or of what is no picture', () {
      expect(isSeeThrough(Uint8List.fromList(const [0xff, 0xd8, 0xff, 0xe0, 0, 16, 1])), isFalse);
      expect(isSeeThrough(utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"/>')), isFalse);
      expect(isSeeThrough(Uint8List(0)), isFalse);
    });

    test('never fails on files that end early', () {
      for (final file in [newPicture(9, 9), ascii.encode('RIFF0000WEBPVP8L'), ascii.encode('GIF89a')]) {
        for (var length = 0; length < 60; length++) {
          isSeeThrough(Uint8List.fromList([...file, ...Uint8List(60)].sublist(0, length)));
        }
      }
    });
  });
}
