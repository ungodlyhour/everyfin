import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'ports.dart';

class ZLibInflater implements Inflater {
  const ZLibInflater();

  @override
  Future<Uint8List> inflate(Uint8List packed, {required int limit}) async {
    final sink = _LimitedSink(limit);
    try {
      final input = ZLibDecoder(raw: true).startChunkedConversion(sink);
      // In small steps, because everything in the step that turns out to be broken is lost.
      const step = 2 * 1024;
      for (var start = 0; start < packed.length && !sink.isFull; start += step) {
        input.add(Uint8List.sublistView(packed, start, min(packed.length, start + step)));
      }
      if (!sink.isFull) {
        input.close();
      }
    } on FormatException {
      // What came out so far is all there is.
    }
    return sink.take();
  }
}

/// Stops taking bytes when it has enough, whatever an archive claims about itself.
class _LimitedSink implements Sink<List<int>> {
  _LimitedSink(this._limit);

  final int _limit;
  final _bytes = BytesBuilder();

  bool get isFull => _bytes.length >= _limit;

  @override
  void add(List<int> data) {
    final room = _limit - _bytes.length;
    if (room > 0) {
      _bytes.add(data.length <= room ? data : data.sublist(0, room));
    }
  }

  @override
  void close() {}

  Uint8List take() => _bytes.takeBytes();
}
