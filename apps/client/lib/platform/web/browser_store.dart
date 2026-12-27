import 'dart:async';
import 'dart:js_interop';

import 'package:core/core.dart';
import 'package:web/web.dart' as web;

/// What the browser keeps for the address of the page. Where it keeps nothing, as in some private windows, all of it holds
/// until the page is closed.
class BrowserStore implements KeyValueStore {
  BrowserStore(this._logger)
    : _kept = _open(() => web.window.localStorage),
      _ofTab = _open(() => web.window.sessionStorage);

  /// Beside the server's own page, which keeps things at the same address.
  static const _prefix = 'everyfin.';

  /// What each tab has for itself, so that two people can be in two of them. A new tab begins with what the last one had.
  static const _ownOfTab = {AccountStore.lastKey};

  final Logger _logger;
  final web.Storage? _kept;
  final web.Storage? _ofTab;

  /// What the browser did not take.
  final _memory = <String, String?>{};

  /// A browser that blocks this throws as soon as it is asked for.
  static web.Storage? _open(web.Storage Function() find) {
    try {
      return find();
    } on Object {
      return null;
    }
  }

  /// The keys that another tab has written. It says nothing about those of its own.
  late final Stream<String> changes = _listen().asBroadcastStream();

  Stream<String> _listen() {
    final changes = StreamController<String>();
    web.window.addEventListener(
      'storage',
      ((web.StorageEvent event) {
        // Without a key, all of it is gone.
        if (event.key case final String key? when key.startsWith(_prefix)) {
          changes.add(key.substring(_prefix.length));
        }
      }).toJS,
    );
    return changes.stream;
  }

  @override
  String? read(String key) {
    if (_memory.containsKey(key)) {
      return _memory[key];
    }

    final name = '$_prefix$key';
    return (_ownOfTab.contains(key) ? _ofTab?.getItem(name) : null) ?? _kept?.getItem(name);
  }

  @override
  Future<void> write(String key, String? value) async {
    final stores = [_kept, if (_ownOfTab.contains(key)) _ofTab];
    try {
      for (final store in stores) {
        value == null ? store!.removeItem('$_prefix$key') : store!.setItem('$_prefix$key', value);
      }
      _memory.remove(key);
    } on Object catch (error) {
      // Full, or there is none.
      _logger.debug('The browser does not keep $key: $error');
      _memory[key] = value;
    }
  }

  static const _leftKey = '${_prefix}left_at';

  /// Notes that the page goes away now, for as long as there is this tab. Without anybody there the next one is as in a new
  /// tab: a browser can also bring this very page back, so there may be an older note.
  void noteLeave({required bool isStillThere}) => _tryAtTab(
    (store) => isStillThere
        ? store.setItem(_leftKey, '${DateTime.timestamp().millisecondsSinceEpoch}')
        : store.removeItem(_leftKey),
  );

  /// How long ago the page went away that was in this tab before. Only says so once. Null for a new tab.
  Duration? takeAbsence() {
    final left = int.tryParse(_ofTab?.getItem(_leftKey) ?? '');
    _tryAtTab((store) => store.removeItem(_leftKey));
    return left == null ? null : Duration(milliseconds: DateTime.timestamp().millisecondsSinceEpoch - left);
  }

  /// What was not kept only means that somebody is asked who they are.
  void _tryAtTab(void Function(web.Storage store) act) {
    try {
      if (_ofTab case final web.Storage store) {
        act(store);
      }
    } on Object catch (error) {
      _logger.debug('The browser does not keep when the page went: $error');
    }
  }

  @override
  Future<void> removeAll(String prefix) async {
    _memory.removeWhere((key, _) => key.startsWith(prefix));
    for (final store in [?_kept, ?_ofTab]) {
      for (final name in [for (var at = 0; at < store.length; at++) store.key(at)!]) {
        if (name.startsWith('$_prefix$prefix')) {
          store.removeItem(name);
        }
      }
    }
  }

  @override
  Future<void> flush() async {}
}
