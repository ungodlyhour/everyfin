import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../accounts/account.dart';
import '../ports.dart';
import 'cast_carrier.dart';

/// What a Chromecast shows the server so that it may play for someone. It gets a sign-in of its own where it can, which
/// ends without theirs.
///
/// Jellyfin ends the previous sign-in for a device identity when it makes the next.
class CastSignIn {
  /// [client] is signed in as [account]. Whatever comes to [onToken] has no place in a log.
  CastSignIn({
    required JellyfinClient client,
    required Account account,
    required KeyValueStore store,
    required Logger logger,
    void Function(String token)? onToken,
  }) : _client = client,
       _deviceId = '${client.identity.deviceId}-cast-${account.userId}',
       _isReceiver = false,
       _key = _keyOf(account),
       _returns = 'castLogout/${account.id}',
       _own = store.read(_keyOf(account)),
       _store = store,
       _onToken = onToken,
       _logger = logger {
    _owners[_key] = _owner;
    unawaited(recover());
    if (_own case final token?) {
      _onToken?.call(token);
    }
  }

  CastSignIn._receiver(CastSignIn parent, int slot)
    : _client = parent._client,
      _isReceiver = true,
      _deviceId = '${parent._deviceId}-fcast-$slot',
      _key = '${parent._key}-fcast-$slot',
      _returns = parent._returns,
      _store = parent._store,
      _logger = parent._logger,
      _onToken = parent._onToken;

  // A new session inherits the page, even if it is still showing exactly the same film.
  // FCast has no rejoin. Reserve its own slot until logout, then reuse it to bound the device list.
  static final _byStore = Expando<Map<String, Object>>();
  Map<String, Object> get _owners => _byStore[_store] ??= {};
  final _owner = Object();
  bool get isCurrent => _owners[_key] == _owner;

  CastSignIn forReceiver() {
    var slot = 0;
    final saved = _saved;
    while (_owners.containsKey('$_key-fcast-$slot') || saved.containsKey('$_key-fcast-$slot')) {
      slot++;
    }
    final login = CastSignIn._receiver(this, slot);
    _owners[login._key] = login._owner;
    return login;
  }

  final JellyfinClient _client;
  final String _deviceId;
  final String _key;
  final bool _isReceiver;

  // Outside the settings removed at sign-out. These credentials can only be returned to this
  // person's server. A running cast keeps its slot reserved until its last report is through.
  final String _returns;
  Map<String, String> get _saved => switch (_store.read(_returns)) {
    final String text => (jsonDecode(text) as Map<String, Object?>).cast<String, String>(),
    null => {},
  };

  Future<void> _save(String token) => _store.write(_returns, jsonEncode(_saved..[_key] = token));

  /// Retry only sign-ins that no connection is using, including after an unclean exit.
  Future<void> recover() async {
    await Future.wait([
      for (final MapEntry(key: slot, value: token) in _saved.entries)
        if (!_owners.containsKey(slot)) _return(slot, token),
    ]);
  }

  Future<void> _return(String slot, String token) async {
    if (!_owners.containsKey(slot)) _onToken?.call(token);
    _owners[slot] = _owner;
    try {
      try {
        await _client.withToken(token).session.reportSessionEnded();
      } on RequestRejected catch (error) {
        if (!error.isUnauthorized) return;
      } on Exception {
        return;
      }
      final saved = _saved..remove(slot);
      await _store.write(_returns, saved.isEmpty ? null : jsonEncode(saved));
    } finally {
      _owners.remove(slot);
    }
  }

  final KeyValueStore _store;
  final void Function(String token)? _onToken;
  final Logger _logger;

  /// Known from the start, because the server still has to hear of it when the store has forgotten the person.
  String? _own;

  /// Asks once more for the token of a new one, when the server may have made it without us hearing of that. It has ended
  /// [_own] then. The server gives such an answer for some minutes.
  Future<String?> Function()? _askAgain;
  Future<void> _last = Future.value();

  /// Below the name of the person, so it goes when they do.
  static String _keyOf(Account account) => '${account.id}/cast';

  /// A missing device sign-in says nothing about permission to use a personal one.
  String? get token => isCurrent ? _own : null;

  /// The device that the server takes for the one with [token] when that does not say who it is.
  String get deviceId => _own == null ? _client.identity.deviceId : _deviceId;

  /// The same for a page that does say who it is, and never takes itself for this device.
  String get ownDeviceId => _deviceId;

  /// Only a clear refusal by the server returns null. A lost answer or a lost cast fails.
  Future<String?> renew({required String name, bool Function()? isWanted}) => _inTurn(() async {
    const gone = CastFailure(CastFailureKind.unreachable, 'The device is left');
    if (!isCurrent) throw gone;
    unawaited(recover());
    final created = await _create(name);
    if (created != null) _onToken?.call(created);
    if (!isCurrent || isWanted?.call() == false) {
      if (created != null) await _retire(created);
      throw gone;
    }
    if (created == null) {
      await _end();
    } else {
      _askAgain = null;
      _own = created;
      await (_isReceiver ? _save(created) : _store.write(_key, created));
    }
    if (!isCurrent) throw gone;
    return created;
  });

  /// Nothing plays there for them any more, or they sign out.
  Future<void> end() => _inTurn(_end);

  Future<void> releaseReceiver() async {
    try {
      await end();
    } finally {
      if (isCurrent) _owners.remove(_key);
    }
  }

  /// A discarded page sign-in also needs a place independent of the next page.
  Future<void> _retire(String token) async {
    final slot = forReceiver();
    await slot._save(token);
    await _return(slot._key, token);
  }

  /// Lets a device in that does not exist, the way someone lets in a TV that shows them a code.
  Future<String?> _create(String name) async {
    final ClientIdentity(:client, :version) = _client.identity;
    final device = JellyfinClient(
      route: _client.route,
      identity: ClientIdentity(client: client, version: version, device: name, deviceId: _deviceId),
      transport: _client.transport,
    ).authentication;
    final QuickConnectResult pending;
    try {
      pending = await device.initiateQuickConnect();
    } on RequestRejected catch (error) {
      if (!error.isUnauthorized) rethrow;
      return _refuse(error);
    }

    Future<String> ask() async {
      final result = await device.authenticateWithQuickConnect(body: QuickConnectDto.of(secret: pending.secret));
      final token = result.accessToken;
      if (token == null || token.isEmpty || token == _client.token) {
        throw const FormatException('Missing device sign-in');
      }
      return token;
    }

    try {
      await _client.authentication.authorizeQuickConnect(code: pending.code);
      return await ask();
    } on RequestRejected catch (error) {
      // A 401 here means the person's own sign-in ended.
      if (error.statusCode != 403) rethrow;
      return _refuse(error);
    } on Exception {
      _askAgain = ask;
      rethrow;
    }
  }

  String? _refuse(RequestRejected error) {
    _logger.debug('The server makes no sign-in for a Chromecast: $error');
    return null;
  }

  Future<void> _end() async {
    if (!isCurrent) return;
    if (_own == null && _askAgain == null) {
      if (!_isReceiver) await recover();
      return;
    }
    final String? newest;
    try {
      newest = await _findNewest();
    } on Exception {
      return;
    }
    _askAgain = null;
    if (!isCurrent) return;
    if (newest != null && newest != _own) _onToken?.call(newest);
    _own = null;
    if (_isReceiver) {
      if (newest != null) {
        if (_saved[_key] != newest) await _save(newest);
        await _return(_key, newest);
      }
    } else {
      final returning = newest == null ? null : _retire(newest);
      await _store.write(_key, null);
      await returning;
    }
  }

  Future<String?> _findNewest() async {
    try {
      return await _askAgain?.call() ?? _own;
    } on RequestRejected catch (error) {
      _logger.debug('The server had made no other sign-in for a Chromecast: $error');
      return _own;
    }
  }

  /// One after the other, so that none gets away that was still being made when the person signed out.
  Future<T> _inTurn<T>(Future<T> Function() work) {
    final turn = _last.then((_) => work());
    _last = turn.then<void>((_) {}, onError: (_) {});
    return turn;
  }
}
