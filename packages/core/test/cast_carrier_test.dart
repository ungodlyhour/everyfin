@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('nobody but the stage knows our own line, so something else can stand beside it', () {
    final knowing = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.readAsStringSync().contains("'package:cast/cast.dart';")) file.uri.pathSegments.last,
    ];

    expect(knowing, ['cast_stage.dart']);
  });
}
