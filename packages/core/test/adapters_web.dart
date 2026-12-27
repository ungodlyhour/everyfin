import 'dart:typed_data';

import 'package:core/core.dart';
import 'package:core/web.dart';
import 'package:web/web.dart' show XMLHttpRequest, window;

const Background testBackground = PageBackground();
const Inflater testInflater = WebInflater();

/// Whoever runs the tests hands out all of the package, and tool/test_in_browser.sh puts there what lies outside of it.
String readFile(String path) {
  final page = window.location.pathname;
  final address = path.startsWith('../../')
      ? '${page.substring(0, page.lastIndexOf('/') + 1)}outside/${path.substring('../../'.length)}'
      : '${page.substring(0, page.lastIndexOf('/.dart_tool/') + 1)}$path';
  final request = XMLHttpRequest()
    ..open('GET', address, false)
    ..send();
  return request.status == 200 ? request.responseText : throw StateError('No file $path: ${request.status}');
}

void writeFile(String path, String text) => throw UnsupportedError('No page may write files');

const isWritingKnown = false;

/// Browsers pack only while somebody waits, so this puts [bytes] into blocks that say of themselves that they are not packed.
List<int> deflate(List<int> bytes, {bool isTight = false}) {
  const most = 0xffff;
  final result = BytesBuilder();
  for (var start = 0; start == 0 || start < bytes.length; start += most) {
    final end = start + most < bytes.length ? start + most : bytes.length;
    final length = end - start;
    result
      ..addByte(end == bytes.length ? 1 : 0)
      ..add([length & 0xff, length >> 8, ~length & 0xff, ~length >> 8 & 0xff])
      ..add(bytes.sublist(start, end));
  }
  return result.takeBytes();
}
