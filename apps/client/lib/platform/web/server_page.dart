import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:ui_web' as ui;

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

import '../browser_page.dart';
import 'browser_store.dart';
import 'browser_trail.dart';
import 'server_around.dart';

/// The page that this app is on. What it shows stands behind the # of its address, which no server gets to see.
class ServerPage implements BrowserPage {
  ServerPage._(this._store, {required this.server}) {
    for (final press in const ['pointerdown', 'keydown']) {
      web.window.addEventListener(press, ((web.Event _) => _trail.notePress()).toJS, true.toJS);
    }
    web.window.addEventListener('click', _onClick.toJS, true.toJS);
    // Flutter calls both devices a mouse on Firefox. Read the unit before Flutter reads and converts the deltas.
    if (ui.browser.isFirefox) {
      web.window.addEventListener('wheel', _onWheel.toJS, web.AddEventListenerOptions(capture: true, passive: true));
    }
  }

  @override
  bool? get wheelInPixels => _wheelInPixels;
  bool? _wheelInPixels;

  void _onWheel(web.WheelEvent event) {
    _wheelInPixels = event.deltaMode == web.WheelEvent.DOM_DELTA_PIXEL;
  }

  /// Only this comes of a press with a screen reader. The click that a mouse ends with has a number, and the first one of a
  /// screen reader has Flutter tell what is on the page.
  void _onClick(web.MouseEvent click) {
    final target = click.target;
    final isFirst = target.isA<web.Element>() && (target! as web.Element).localName == 'flt-semantics-placeholder';
    if (click.detail == 0 && !isFirst) {
      _trail.notePress();
    }
  }

  /// With somebody signed in, the server is the one that was here the last time. Otherwise [connector] looks for it.
  static Future<ServerPage> open(BrowserStore store, {required ServerConnector connector}) async =>
      ServerPage._(store, server: await _findServer(store, connector));

  static const _serverKey = 'page_server';

  static Future<ServerInfo?> _findServer(BrowserStore store, ServerConnector connector) async {
    final address = serverAround(Uri.base);
    if (address == null) {
      return null;
    }

    final kept = _read(store.read(_serverKey), address);
    if (kept != null && (store.read(AccountStore.accountsKey) ?? '[]') != '[]') {
      return kept;
    }

    final found = await connector.find(address);
    // If this cannot be kept, the next start asks again.
    await store
        .write(
          _serverKey,
          found == null ? null : jsonEncode({'id': found.id, 'name': found.name, 'version': found.version}),
        )
        .onError<BrowserIsFull>((_, _) {});
    return found;
  }

  static ServerInfo? _read(String? text, Uri address) => switch (jsonDecode(text ?? 'null')) {
    {'id': final String id, 'name': final String name, 'version': final String version} => ServerInfo(
      id: id,
      name: name,
      version: version,
      baseUrl: address,
    ),
    _ => null,
  };

  final BrowserStore _store;
  final _trail = BrowserTrail(_Tab(), run: _newRun());

  static String _newRun() => Random.secure().nextInt(1 << 30).toRadixString(36);

  @override
  final ServerInfo? server;

  @override
  late final Duration? away = _store.takeAbsence();

  @override
  Stream<String?> get changesInStore => _store.changes;

  @override
  void begin({
    required Future<void> Function() goBack,
    required void Function(String address) open,
    required bool Function() isStillThere,
  }) {
    web.window.addEventListener('pagehide', ((web.Event _) => _store.noteLeave(isStillThere: isStillThere())).toJS);
    _trail.begin(goBack: goBack, open: open);
  }

  @override
  void show(List<OpenPage> pages) => _trail.show(pages);

  /// Its start has a checksum of everything in its name, see tool/pack_web.py.
  static final _start = RegExp(r'src="(start\.[^"]+)"');

  /// What is no page of ours says nothing, because only a proxy may have answered. Once the plugin is gone there is no page.
  @override
  Future<bool?> isOld() async {
    try {
      final answer = await web.window.fetch('./'.toJS, web.RequestInit(cache: 'no-cache')).toDart;
      if (answer.status == 404) {
        return false;
      }

      final now = _start.firstMatch((await answer.text().toDart).toDart)?[1];
      return now == null ? null : web.document.querySelector('script[src="$now"]') == null;
    } on Object {
      return null;
    }
  }

  @override
  void loadAnew() => web.window.location.reload();
}

extension type _Entry._(JSObject _) implements JSObject {
  external factory _Entry({int place, String key});

  external int? get place;
  external String? get key;
}

class _Tab implements TabHistory {
  static final _history = web.window.history;

  @override
  TrailMark? get mark => switch (_history.state) {
    final JSObject state => switch (_Entry._(state)) {
      _Entry(:final int place, :final String key) => (place: place, key: key),
      _ => null,
    },
    _ => null,
  };

  @override
  String get address => web.window.location.hash.replaceFirst(RegExp('^#/?'), '');

  /// The page itself has no # as long as there is nothing to say.
  static String _write(String address) =>
      address.isEmpty ? web.window.location.pathname + web.window.location.search : '#$address';

  @override
  void push(TrailMark mark, String address) =>
      _history.pushState(_Entry(place: mark.place, key: mark.key), '', _write(address));

  @override
  void replace(TrailMark mark, String address) =>
      _history.replaceState(_Entry(place: mark.place, key: mark.key), '', _write(address));

  @override
  void go(int steps) => _history.go(steps);

  @override
  set onMove(void Function() onMove) => web.window.addEventListener('popstate', ((web.Event _) => onMove()).toJS);
}
