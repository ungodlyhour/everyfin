import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'video_source.dart';

/// A [VideoSource] for a page in a browser, in the program that has handed out the page: `web_door.dart`.
class FarVideos implements VideoSource {
  FarVideos._(this._address);

  static Future<VideoSource> serve({bool isTrusted = true}) async =>
      FarVideos._(Uri.parse(await _tell(isTrusted ? 'start' : 'start-untrusted')));

  /// One line of what the tests say.
  static void say(String line) => unawaited(_tell('say', line));

  final Uri _address;
  int _pieces = 3;

  @override
  int get pieces => _pieces;

  @override
  set pieces(int count) {
    _pieces = count;
    unawaited(_tell('pieces/${_address.port}', '$count'));
  }

  bool _isEmpty = false;

  @override
  bool get isEmpty => _isEmpty;

  @override
  set isEmpty(bool isSo) {
    _isEmpty = isSo;
    unawaited(_tell('empty/${_address.port}', '$isSo'));
  }

  @override
  Future<int> countAsked([String? name]) async => int.parse(await _tell('asked/${_address.port}', name ?? ''));

  @override
  Uri find(String name) => _address.resolve(name);

  @override
  Future<void> close() => _tell('close/${_address.port}');

  static Future<String> _tell(String what, [String more = '']) async {
    final answer = await web.window.fetch('/tell/$what'.toJS, web.RequestInit(method: 'POST', body: more.toJS)).toDart;
    return (await answer.text().toDart).toDart;
  }
}
