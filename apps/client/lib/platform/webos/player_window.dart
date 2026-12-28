import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

import '../../constants.dart';
import 'film_plane.dart';

/// The window behind the app that an LG TV shows films in. It makes one when it is asked to, and the program around the app does that
/// (`webos_window.cc`). It stays for as long as somebody can see the app: a TV can freeze when it goes before the film in it. A TV with
/// webOS 4 makes none, and has a [FilmPlane] instead.
class FilmWindow {
  FilmWindow({required Logger logger, FilmPlane? plane}) : _logger = logger, _plane = plane;

  static const _channel = MethodChannel('everyfin/film_windows');

  final Logger _logger;
  final FilmPlane? _plane;
  String? _name;
  bool _isStale = false;

  /// While the TV makes one, so that nobody has it make a second one.
  Future<String>? _making;

  /// Whether the TV has something for films and keeps it from the app.
  bool get isRefused => _plane?.isRefused ?? false;

  /// The app is out of sight, and what its windows are worth afterwards is up to the TV.
  void onHidden() => _isStale = true;

  /// The name of the window. The last one is given back where it [isFree] of films. Empty when the TV makes none.
  Future<String> open({required bool isFree}) async {
    final last = _name;
    if (last != null && !_isStale && !isRefused) {
      return last;
    }

    return _making ??= _make(last, isFree: isFree).whenComplete(() => _making = null);
  }

  Future<String> _make(String? last, {required bool isFree}) async {
    _isStale = false;
    if (last == FilmPlane.window && !isRefused) {
      return FilmPlane.window;
    }

    final name = await _ask<String>('open', const <String, Object?>{});
    if (last != null && last != FilmPlane.window && isFree) {
      await _ask<void>('close', {'name': last});
    }
    _name = name ?? ((_plane?.open() ?? false) ? FilmPlane.window : null);
    return _name ?? '';
  }

  /// Whether it shows a film of which the TV has not said how large it is. The plane stays black until it has heard that.
  bool get showsUnknown => _name != FilmPlane.window;

  /// Shows the [part] of the picture in that [place] of the app, both in pixels.
  Future<void> show(Rect part, {required Rect place}) async {
    // The plane shows all of it, on the whole screen.
    if (_name != FilmPlane.window) {
      await _ask<void>('place', {'name': _name, 'part': _toList(part), 'place': _toList(place)});
    }
  }

  static List<int> _toList(Rect rect) => [rect.left.round(), rect.top.round(), rect.width.round(), rect.height.round()];

  Future<T?> _ask<T>(String what, Map<String, Object?> how) async {
    final watch = Stopwatch()..start();
    try {
      final answer = await _channel.invokeMethod<T>(what, how).timeout(filmCallLimit);
      _logger.debug('The window for films: $what $how took ${watch.elapsedMilliseconds} ms');
      return answer;
    } on Exception catch (error) {
      _logger.error('The window for films: $what $how', error);
      return null;
    }
  }
}
