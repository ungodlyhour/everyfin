import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// With each of the files that one of them may choose from.
final _import = RegExp('^(?:import|export|part) .*?;', multiLine: true, dotAll: true);
final _name = RegExp("'([^']+)'");

/// The files of ours that make the app which begins with [start].
Set<String> findCode(String start) {
  final code = <String>{};
  final open = [File(start).absolute.uri];
  while (open.isNotEmpty) {
    final file = open.removeLast();
    if (!code.add(file.path)) {
      continue;
    }

    for (final name
        in _import.allMatches(File.fromUri(file).readAsStringSync()).expand((line) => _name.allMatches(line[0]!))) {
      final uri = Uri.parse(name[1]!.replaceFirst('package:client/', Directory('lib').absolute.uri.toString()));
      uri.scheme == 'dart' || uri.scheme == 'package' ? null : open.add(file.resolveUri(uri));
    }
  }
  return code;
}

/// Google's terms (3.4.2) let nothing but its own code for casting lead to our page on a Chromecast, and only the app for
/// Android can have that.
void main() {
  const named = 'platform/android/host_google_cast.dart';

  test('our page for Chromecasts is named nowhere but beside the code of Google', () {
    final files = Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith('.dart'));

    expect(
      [
        for (final file in files)
          if (file.readAsStringSync().contains('everyfinCastPage')) file.path,
      ],
      ['lib/$named'],
    );
  });

  final starts = [
    for (final file in Directory('lib').listSync().whereType<File>())
      if (file.uri.pathSegments.last.startsWith('main_')) file.path,
  ]..sort();

  for (final start in starts) {
    final isForAndroid = start == 'lib/main_android.dart';
    test('$start ${isForAndroid ? 'may have' : 'has none of'} that', () {
      final code = findCode(start);

      expect(code.length, greaterThan(300));
      expect(code.any((file) => file.endsWith(named)), isForAndroid);
    });
  }
}
