import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// The last moment of a page: somebody closes it or goes elsewhere. Now and then the browser puts it aside and brings it back.
/// It still sends what it is asked for here, if a body is small, but no answer reaches the page any more.
class PageEnd {
  PageEnd._() {
    _listen('pagehide', (event) => _isTooEarly(event) ? _listen('unload', _end, isOnce: true) : _end(event));
    _listen('pageshow', (_) {
      if (_isGone) {
        _isGone = false;
        _returns.add(null);
      }
    });
  }

  static final instance = PageEnd._();

  bool _isGone = false;
  final _ends = StreamController<void>.broadcast(sync: true);
  final _returns = StreamController<void>.broadcast(sync: true);

  Stream<void> get ends => _ends.stream;
  Stream<void> get returns => _returns.stream;

  /// Whether nobody has come back since the end.
  bool get isGone => _isGone;

  /// Firefox drops what a page asks for while it hears `pagehide` of a tab that is closed, and sends it right after that. It
  /// keeps no page that listens for that later moment, so this only does once the page is lost anyway.
  static bool _isTooEarly(web.Event event) =>
      web.window.has('mozInnerScreenX') && !(event as web.PageTransitionEvent).persisted;

  void _end(web.Event _) {
    if (!_isGone) {
      _isGone = true;
      _ends.add(null);
    }
  }

  static void _listen(String event, void Function(web.Event event) onEvent, {bool isOnce = false}) =>
      web.window.addEventListener(event, onEvent.toJS, web.AddEventListenerOptions(once: isOnce));
}
