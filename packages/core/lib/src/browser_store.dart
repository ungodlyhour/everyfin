import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'accounts/account.dart';
import 'ports.dart';

/// There was no room in the browser, so what it keeps is older than what is known here.
class BrowserIsFull implements Exception {
  const BrowserIsFull(this.key);

  final String key;

  @override
  String toString() => 'The browser has no room for $key';
}

/// What the browser keeps for the page. Where it keeps nothing, as in some private windows, all of it holds until the page is
/// closed.
class BrowserStore implements KeyValueStore {
  /// The [name] sets it apart from what other pages keep at the same address.
  BrowserStore(this._logger, {required String name})
    : _prefix = '$name:',
      _kept = _open(() => web.window.localStorage),
      _ofTab = _open(() => web.window.sessionStorage);

  /// What each tab has for itself, so that two people can be in two of them. A new tab begins with what the last one had.
  static const _ownOfTab = {AccountStore.lastKey};

  final Logger _logger;
  final String _prefix;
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

  /// The keys that another tab has written, and null when somebody has cleared all of it. It says nothing about those of its own.
  late final Stream<String?> changes = _listen().asBroadcastStream();

  Stream<String?> _listen() {
    final changes = StreamController<String?>();
    web.window.addEventListener(
      'storage',
      ((web.StorageEvent event) {
        switch (event.key) {
          case null:
            _memory.clear();
            changes.add(null);
          case final String name when name.startsWith(_prefix):
            final key = name.substring(_prefix.length);
            _memory.remove(key);
            changes.add(key);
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

  /// Throws [BrowserIsFull] when the next start would find something older.
  @override
  Future<void> write(String key, String? value) async {
    final name = '$_prefix$key';
    final stores = [_kept, if (_ownOfTab.contains(key)) _ofTab];
    try {
      for (final store in stores) {
        value == null ? store!.removeItem(name) : store!.setItem(name, value);
      }
      _memory.remove(key);
    } on Object catch (error) {
      // Full, or there is none.
      _logger.debug('The browser does not keep $key: $error');
      _memory[key] = value;
      if (_kept?.getItem(name) case final String older when older != value) {
        throw BrowserIsFull(key);
      }
    }
  }

  late final _leftKey = '${_prefix}left_at';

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
