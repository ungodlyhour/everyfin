import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'ports.dart';

/// Has the browser do it, beside the page.
class WebInflater implements Inflater {
  const WebInflater();

  @override
  Future<Uint8List> inflate(Uint8List packed, {required int limit}) async {
    final stream = web.DecompressionStream('deflate-raw');
    final result = BytesBuilder(copy: false);
    final reader = stream.readable.getReader() as web.ReadableStreamDefaultReader;
    unawaited(_feed(stream.writable.getWriter(), packed));
    try {
      while (result.length < limit) {
        final read = await reader.read().toDart;
        if (read.done) {
          break;
        }

        final bytes = (read.value! as JSUint8Array).toDart;
        final room = limit - result.length;
        result.add(bytes.length <= room ? bytes : Uint8List.sublistView(bytes, 0, room));
      }
    } on Object {
      // Broken from here on. What came out so far is all there is.
    }
    unawaited(reader.cancel().toDart.then<void>((_) {}, onError: (_) {}));
    return result.takeBytes();
  }

  static Future<void> _feed(web.WritableStreamDefaultWriter writer, Uint8List packed) async {
    try {
      // In small steps, because everything in the step that turns out to be broken is lost.
      const step = 2 * 1024;
      for (var start = 0; start < packed.length; start += step) {
        // What came out and was not read yet is lost as well, so the next step comes once all of it is.
        await writer.ready.toDart;
        await writer.write(Uint8List.fromList(packed.sublist(start, min(packed.length, start + step))).toJS).toDart;
      }
      await writer.ready.toDart;
      await writer.close().toDart;
    } on Object {
      // Whoever reads hears of it as well.
    }
  }
}
