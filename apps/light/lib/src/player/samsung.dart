import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'av_capabilities.dart';
import 'av_play.dart';
import 'av_player.dart';

/// Load $WEBAPIS/webapis/webapis.js before the app. All pages share the same decoder.
final samsungPlayer = _attach();

@JS('webapis.avplay')
external _Native? get _native;
@JS('webapis.productinfo.isUdPanelSupported')
external bool _uhd();
@JS('webapis.avinfo.isHdrTvSupport')
external bool _hdr();
@JS('tizen.systeminfo.getCapability')
external String _capability(String name);

bool get hasSamsungPlayer {
  installArrayAt();
  return _ask(() => _native) != null;
}

T? _ask<T>(T Function() read) {
  try {
    return read();
  } on Object {
    return null;
  }
}

AvCapabilities askSamsung() => AvCapabilities(
  platform: _ask(() => _capability('http://tizen.org/feature/platform.version')),
  uhd: _ask(() => _uhd()),
  hdr: _ask(() => _hdr()),
);

@JS('Array.prototype')
external JSObject get _arrays;
@JS('Object.defineProperty')
external void _define(JSObject object, String name, JSObject descriptor);

/// dart2js unwinds an async try/finally with stack.at(-1). On Chromium 69 an
/// exception there repeats forever, even for a simple failed prepare.
void installArrayAt() {
  if (_arrays.has('at')) return;
  JSAny? at(JSArray<JSAny?> list, JSNumber? index) {
    final i = index?.toDartDouble ?? 0;
    final place = i.isNaN ? 0 : i.truncateToDouble();
    final length = list.toDart.length;
    final key = place < 0 ? length + place : place;
    return list.getProperty(key.toJS);
  }

  _define(_arrays, 'at', {'value': at.toJSCaptureThis, 'writable': true, 'configurable': true}.jsify()! as JSObject);
}

AvPlayer _attach() {
  final native = _ask(() => _native);
  final player = AvPlayer(native == null ? null : _Samsung(native));
  if (const String.fromEnvironment('MEASURE') != '') {
    player.onFirstMovement = () => web.document.querySelector('.watch')?.classList.add('moving');
  }
  void visibility(web.Event? _) => player.setHidden(web.document.hidden);
  web.document.addEventListener('visibilitychange', visibility.toJS);
  web.window.addEventListener('pagehide', ((web.Event _) => player.rest()).toJS);
  visibility(null);
  return player;
}

/// Call again when the page or the space it leaves for the video changes size.
void showVideoIn(web.Element? space) {
  if (space == null) return samsungPlayer.setFrame(fullScreen);
  final box = space.getBoundingClientRect();
  final frame = pageRect(
    left: box.left,
    top: box.top,
    width: box.width,
    height: box.height,
    pageWidth: web.window.innerWidth.toDouble(),
    pageHeight: web.window.innerHeight.toDouble(),
  );
  if (frame != null) samsungPlayer.setFrame(frame);
}

extension type _Native(JSObject _) implements JSObject {
  external void open(String address);
  external void setListener(JSObject listener);
  external void setDisplayRect(int x, int y, int width, int height);
  external void setDisplayMethod(String mode);
  external void setSilentSubtitle(bool silent);
  external void prepareAsync(JSFunction ready, JSFunction failed);
  external void seekTo(int ms, JSFunction there, JSFunction failed);
  external void play();
  external void pause();
  external void stop();
  external void close();
  external int getDuration();
  external int getCurrentTime();
  external String getStreamingProperty(String name);
  external JSArray<_Track> getTotalTrackInfo();
  external JSArray<_Track> getCurrentStreamInfo();
  external void setSelectTrack(String type, int index);
}

extension type _Track(JSObject _) implements JSObject {
  external int get index;
  external String get type;
  @JS('extra_info')
  external String? get extra;
  AvTrack get track => AvTrack(type, index, extra);
}

class _Samsung implements AvPlay {
  _Samsung(this._tv);

  final _Native _tv;
  final _clear = web.HTMLStyleElement()..textContent = 'html,body{background:transparent!important}';
  final _object = web.HTMLObjectElement()
    ..type = 'application/avplayer'
    // Leave an empty fallback where a browser would paint its missing plug-in message.
    ..appendChild(web.HTMLSpanElement())
    ..style.cssText = 'position:fixed;z-index:-1;pointer-events:none;background:transparent';

  @override
  void open(String address) {
    web.document.head!.appendChild(_clear);
    web.document.body!.prepend(_object);
    _tv.open(address);
  }

  @override
  void setDisplayRect(AvRect rect) {
    _object.style
      ..left = '${rect.x * 100 / fullScreen.width}%'
      ..top = '${rect.y * 100 / fullScreen.height}%'
      ..width = '${rect.width * 100 / fullScreen.width}%'
      ..height = '${rect.height * 100 / fullScreen.height}%';
    _tv.setDisplayRect(rect.x, rect.y, rect.width, rect.height);
  }

  @override
  void setDisplayMethod(String mode) => _tv.setDisplayMethod(mode);
  @override
  void setSilentSubtitle(bool silent) => _tv.setSilentSubtitle(silent);

  // Messages can contain the complete address, including the server's token.
  static final _name = RegExp(r'^[A-Za-z][A-Za-z0-9_]{0,79}$');
  String _reason(JSAny? error) {
    final name = error.isA<JSString>() ? error : _ask(() => (error as JSObject)['name']);
    if (name.isA<JSString>()) {
      final text = (name as JSString).toDart;
      if (_name.hasMatch(text)) return text;
    }
    return 'AVPlayError';
  }

  @override
  String errorName(Object error) => _reason(error as JSAny);

  JSFunction _failure(void Function(String) failed) => ((JSAny? error) => failed(_reason(error))).toJS;

  @override
  void setListener(AvListener listener) {
    final error = _failure(listener.error);
    _tv.setListener(
      {
            'onbufferingstart': (() => listener.buffering(true)).toJS,
            'onbufferingprogress': ((JSAny? _) => listener.buffering(true)).toJS,
            'onbufferingcomplete': (() => listener.buffering(false)).toJS,
            'oncurrentplaytime': listener.time.toJS,
            'onstreamcompleted': listener.completed.toJS,
            'onerror': error,
            'onerrormsg': error,
            'onevent': ((String name, JSAny? _) {
              if (name == 'PLAYER_MSG_RESOLUTION_CHANGED') listener.resized();
            }).toJS,
            'onsubtitlechange': ((JSAny? duration, String text, JSAny? type, JSAny? _) {
              listener.subtitle(int.tryParse('$duration') ?? 0, text, '$type' == '1');
            }).toJS,
          }.jsify()!
          as JSObject,
    );
  }

  @override
  void prepareAsync(void Function() ready, void Function(String) failed) =>
      _tv.prepareAsync(ready.toJS, _failure(failed));
  @override
  void seekTo(int ms, void Function() there, void Function(String) failed) =>
      _tv.seekTo(ms, there.toJS, _failure(failed));
  @override
  void play() => _tv.play();
  @override
  void pause() => _tv.pause();
  @override
  void stop() => _tv.stop();
  @override
  void close() {
    try {
      _tv.close();
    } finally {
      _object.remove();
      _clear.remove();
    }
  }

  @override
  int getDuration() => _tv.getDuration();
  @override
  int getCurrentTime() => _tv.getCurrentTime();
  @override
  String getStreamingProperty(String name) => _tv.getStreamingProperty(name);
  @override
  List<AvTrack> getTotalTrackInfo() => [for (final track in _tv.getTotalTrackInfo().toDart) track.track];
  @override
  List<AvTrack> getCurrentStreamInfo() => [for (final track in _tv.getCurrentStreamInfo().toDart) track.track];
  @override
  void setSelectTrack(String type, int index) => _tv.setSelectTrack(type, index);
}
