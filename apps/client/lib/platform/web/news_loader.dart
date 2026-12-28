import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

/// Reads a list that grows for hls.js, which by itself fetches all of it again for each new piece. After three hours of a channel
/// that is 2 Mbit/s. This way it only gets what is new, as lists may say that, and adds it to what it knows.
class NewsLoader {
  /// [countKnown] says how many pieces hls.js knows.
  NewsLoader(Uri uri, this._relay, {required int Function() countKnown})
    : _list = GrowingList(uri),
      _countKnown = countKnown;

  final GrowingList _list;
  final PlaylistRelay _relay;
  final int Function() _countKnown;

  /// Whether there was no way to the server the last time.
  bool get isCutOff => _isCutOff;
  bool _isCutOff = false;

  /// What hls.js makes a loader of, each time that it wants the list.
  late final JSFunction maker = ((JSAny? _) => _make()).toJS;

  JSObject _make() {
    final loader = JSObject();
    var isOver = false;
    void end() => isOver = true;
    void load(JSObject question, JSAny? _, _Ears ears) {
      loader['context'] = question;
      final since = web.window.performance.now();
      unawaited(
        _read().then(
          (text) => isOver ? null : ears.onSuccess(_Answer(url: '${_list.uri}', data: text), _count(since), question),
          onError: (Object error) => isOver
              ? null
              : ears.onError(
                  _Answer(code: error is StreamRefused ? 404 : 0, text: '$error'),
                  question,
                  null,
                  _count(since),
                ),
        ),
      );
    }

    return loader
      ..['load'] = load.toJS
      ..['abort'] = end.toJS
      ..['destroy'] = end.toJS;
  }

  Future<String> _read() async {
    try {
      await _list.readNew(_relay, limit: growingWaitLimit);
      _isCutOff = false;
    } on StreamRefused {
      rethrow;
    } on PlayerException {
      _isCutOff = true;
      // Nothing new comes then. For how long that is worth waiting, others decide.
      if (_list.count == 0) {
        rethrow;
      }
    }
    // It finds by the last one that it knows where to go on.
    return _list.write(first: 0, known: max(0, min(_countKnown(), _list.count) - 1));
  }

  /// What hls.js counts of an answer to a question [since] then.
  JSObject _count(double since) {
    final now = web.window.performance.now();
    return {
          'aborted': false,
          'loaded': _list.lastWeight,
          'total': _list.lastWeight,
          'retry': 0,
          'chunkCount': 0,
          'bwEstimate': 0,
          'loading': {'start': since, 'first': now, 'end': now},
          'parsing': {'start': 0, 'end': 0},
          'buffering': {'start': 0, 'first': 0, 'end': 0},
        }.jsify()!
        as JSObject;
  }
}

extension type _Ears._(JSObject _) implements JSObject {
  external void onSuccess(_Answer answer, JSObject stats, JSObject question);
  external void onError(_Answer answer, JSObject question, JSAny? response, JSObject stats);
}

extension type _Answer._(JSObject _) implements JSObject {
  external factory _Answer({String url, String data, int code, String text});
}
