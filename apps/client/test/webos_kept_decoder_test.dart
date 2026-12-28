import 'dart:io';

import 'package:client/platform/webos/kept_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('kept_decoder');
    addTearDown(() => root.deleteSync(recursive: true));
  });

  void put(String path, [String text = '']) => File('${root.path}$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  for (final (chip, device, isKept) in [
    ('k5lp', null, true),
    ('K3LP\n', null, true),
    ('k5lp', '/dev/rtkmem', false),
    ('k6hp', null, false),
    (null, null, false),
  ]) {
    test('a TV with the chip $chip and ${device ?? 'no device'} keeps its decoder: $isKept', () {
      if (chip != null) {
        put(chipFile, chip);
      }
      if (device != null) {
        put(device);
      }

      expect(keepsDecoder(root: root.path), isKept);
    });
  }
}
