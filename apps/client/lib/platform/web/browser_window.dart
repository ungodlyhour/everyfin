import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:flutter/gestures.dart';
import 'package:web/web.dart' as web;

import '../../i18n.dart';
import '../platform.dart';

extension on web.EventTarget {
  void hear(String event, void Function() onEvent, {bool isFirst = false}) =>
      addEventListener(event, ((web.Event _) => onEvent()).toJS, isFirst.toJS);
}

bool _matches(String query) => web.window.matchMedia(query).matches;

/// What the device of this page is held or used like. Browsers do not say what it is.
DeviceKind findDeviceKind() {
  if (!_matches('(pointer: coarse)')) {
    return DeviceKind.computer;
  }

  final web.Screen(:width, :height) = web.window.screen;
  return (width < height ? width : height) < _leastTablet ? DeviceKind.phone : DeviceKind.tablet;
}

/// The shorter side in points, as Android has it.
const _leastTablet = 600;

/// What there is to use the page with. That changes when a mouse comes to a tablet.
Observable<AtHand> watchHands() {
  const finePointer = '(any-pointer: fine)';
  // A keyboard says nothing of itself. Where there is a mouse there mostly is one, and a phone shows its own.
  AtHand look() =>
      (touch: web.window.navigator.maxTouchPoints > 0, pointer: _matches(finePointer), keyboard: _matches(finePointer));

  final hands = Observable(look());
  web.window.matchMedia(finePointer).hear('change', () => hands.value = look());
  return hands;
}

/// Tells Flutter that the mouse has left the page. A browser says where it was last, which can be anywhere on it, and Flutter
/// takes that for a mouse that rests there.
void watchMouseLeave() {
  PointerHoverEvent? last;
  GestureBinding.instance.pointerRouter.addGlobalRoute((event) {
    if (event is PointerHoverEvent && event.kind == PointerDeviceKind.mouse) {
      last = event;
    }
  });
  void onLeave(web.PointerEvent event) {
    // A drag goes on out there.
    if (last case PointerHoverEvent(
      :final device,
      :final kind,
      :final viewId,
      :final position,
    ) when event.pointerType == 'mouse' && event.buttons == 0) {
      GestureBinding.instance.handlePointerEvent(
        PointerRemovedEvent(device: device, kind: kind, viewId: viewId, position: position),
      );
    }
  }

  web.document.documentElement!.addEventListener('pointerleave', onLeave.toJS);
}

/// Takes away what the page shows until the app has something to show.
void endStart() => web.document.getElementById('start')?.remove();

/// The page over the whole screen. Null where the browser does not let pages do that, as on an iPhone.
class BrowserFullScreen implements FullScreen {
  BrowserFullScreen._() {
    web.document.hear('fullscreenchange', () => isOn.value = web.document.fullscreenElement != null);
  }

  static BrowserFullScreen? find() => web.document.fullscreenEnabled ? BrowserFullScreen._() : null;

  @override
  final Observable<bool> isOn = Observable(false);

  /// Also when the browser itself fills the screen, which it does not tell with [isOn] and which no page can end.
  bool get isScreenFilled => isOn.value || _matches('(display-mode: fullscreen)');

  @override
  Future<void> set({required bool isOn}) async {
    try {
      await (isOn ? web.document.documentElement!.requestFullscreen() : web.document.exitFullscreen()).toDart;
    } on Object {
      // Only a press lets a page do that, and the window may have left the screen already.
    }
  }
}

/// Keeps the screen from going dark. A browser takes that back whenever the page is out of sight.
class ScreenLight {
  ScreenLight(this._logger) {
    web.document.hear('visibilitychange', () => unawaited(_follow()));
  }

  final Logger _logger;
  bool _isOn = false;
  web.WakeLockSentinel? _lock;
  bool _isAsking = false;

  Future<void> set({required bool isOn}) {
    _isOn = isOn;
    return _follow();
  }

  Future<void> _follow() async {
    if (_isAsking || web.document.visibilityState != 'visible') {
      return;
    }

    _isAsking = true;
    try {
      while (_isOn != (_lock != null && !_lock!.released)) {
        if (_isOn) {
          _lock = await web.window.navigator.wakeLock.request('screen').toDart;
        } else {
          await _lock!.release().toDart;
          _lock = null;
        }
      }
    } on Object catch (error) {
      // Not over plain HTTP. There a video keeps the screen on by itself for as long as it plays.
      _logger.debug('The screen may go dark: $error');
    } finally {
      _isAsking = false;
    }
  }
}

/// A page that is closed, or that the browser puts aside for somebody who may go back to it.
class PageRest implements SleepWatch {
  @override
  void Function() listen({required Future<void> Function() onSleep, required void Function() onWake}) {
    final hide = ((web.Event _) => unawaited(onSleep())).toJS;
    final show = ((web.PageTransitionEvent event) => event.persisted ? onWake() : null).toJS;
    web.window
      ..addEventListener('pagehide', hide)
      ..addEventListener('pageshow', show);
    return () => web.window
      ..removeEventListener('pagehide', hide)
      ..removeEventListener('pageshow', show);
  }
}

/// Other pages, each in a tab of its own.
class NewTabs implements OtherApps {
  const NewTabs();

  /// An address from a server could also begin a script.
  static const _schemes = {'http', 'https'};

  @override
  Future<bool> open(Uri page) async {
    if (!_schemes.contains(page.scheme)) {
      return false;
    }

    (web.document.createElement('a') as web.HTMLAnchorElement)
      ..href = '$page'
      ..target = '_blank'
      // The other page learns neither where this one is nor gets a hold on it.
      ..rel = 'noopener noreferrer'
      ..click();
    return true;
  }
}

/// Pages get their addresses from [BrowserPage], and no other app opens this one.
class NoLinks implements AppLinks {
  const NoLinks();

  @override
  Future<void> begin(void Function(String address) onOpen) async {}
}

/// No page may look for servers around it.
class NoDiscovery implements ServerDiscovery {
  const NoDiscovery();

  @override
  Stream<DiscoveredServer> search() => const Stream.empty();
}

class BrowserClock implements DeviceClock {
  final _watch = Stopwatch()..start();

  @override
  DateTime now() => DateTime.now();

  /// Some browsers let it rest while the computer sleeps.
  @override
  Duration get uptime => _watch.elapsed;

  @override
  bool get hasTimeZone => true;

  @override
  bool get canSetTimeZone => false;

  @override
  void setTimeZone(String? rule) {}
}
