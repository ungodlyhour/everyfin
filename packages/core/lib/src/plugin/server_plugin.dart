import 'dart:async';
import 'dart:convert';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../observable.dart';
import '../ports.dart';
import '../realtime/server_events.dart';
import '../same_json.dart';
import 'plugin_answer.dart';

/// Only a reason to ask. The answer to about decides whether to share anything.
bool isDebugMessage(ServerEvent event) => switch (event.fields) {
  {'Name': 'DisplayMessage', 'Arguments': {'Everyfin': 'debug'}} => true,
  _ => false,
};

/// Our plugin on the server, and what it does for this person. What it said last is there from the start, until it says
/// something else.
class ServerPlugin {
  ServerPlugin({
    required JellyfinClient client,
    required ServerEvents events,
    required KeyValueStore store,
    required String accountId,
    required bool Function() isKnown,
    required Logger logger,
    this.steadyNow = DateTime.now,
  }) : _client = client,
       _store = store,
       _accountId = accountId,
       _isKnown = isKnown,
       _logger = logger {
    events.isConnected.listen(_onLine);
    events.on(SessionMessageType.generalCommand).where(isDebugMessage).listen((_) {
      if (_hasStarted && _isKnown()) unawaited(ask());
    });
  }

  static const _address = '/everyfin/api/about';

  /// What somebody on this device was told last. Null when that was nothing, or is not known.
  static PluginAnswer? recall(KeyValueStore store, String accountId) {
    try {
      return PluginAnswer.read(jsonDecode(store.read(_keyOf(accountId)) ?? 'null'));
    } on FormatException {
      return null;
    }
  }

  static String _keyOf(String accountId) => '$accountId/plugin';

  final JellyfinClient _client;
  final KeyValueStore _store;
  final String _accountId;

  /// Whether the person is still on this device. If not, nothing of theirs may come back to it.
  final bool Function() _isKnown;
  final Logger _logger;

  /// Null on a server without the plugin, or with one from before it had features.
  late final answer = Observable(recall(_store, _accountId));

  /// Only what the server said during this sign-in. A saved offer cannot authorise sending a report.
  final current = Observable<PluginAnswer?>(null);

  /// Measure any time left from the question, so even a slow answer cannot extend it.
  final DateTime Function() steadyNow;
  late DateTime _askedAt;
  DateTime get askedAt => _askedAt;

  final _offers = <PluginFeature, Observable<FeatureOffer?>>{};
  int _attempt = 0;
  Future<void>? _asking;
  Exception? _uncertain;
  bool _hasStarted = false;

  bool _isCut = false;

  /// What [feature] does for this person. Null as long as it does nothing, and then the app goes on without it. Changes
  /// only when something about this feature does.
  Observable<FeatureOffer?> offer(PluginFeature feature) =>
      _offers.putIfAbsent(feature, () => Observable(answer.value?.offer(feature)));

  /// Everything that is on the screen has been asked for and is there, so that this is in nobody's way.
  Future<void> start() {
    _hasStarted = true;
    return _asking ?? ask();
  }

  /// Returning to the foreground can bring news even on a device that never opened a line.
  /// A line that was cut will ask for itself when it comes back.
  void show() {
    if (!_isCut && current.value?.supports(PluginFeature.debug) == true) unawaited(start());
  }

  /// Asks what there is now. A feature that has gone in between answers with 404, and whoever hears that asks as well.
  Future<void> ask() {
    final attempt = ++_attempt;
    return _asking = _ask(attempt).whenComplete(() {
      if (attempt == _attempt) {
        _asking = null;
      }
    });
  }

  /// For a choice that would lose something without the feature. A saved answer or a failed request cannot decide it.
  Future<bool> confirms(PluginFeature feature) async {
    if (_asking == null && (_attempt == 0 || _uncertain != null)) {
      await ask();
    }
    while (_asking != null) {
      await _asking;
    }
    if (_uncertain case final Exception error) {
      throw error;
    }
    if (answer.value?.lacks(feature) ?? true) {
      return false;
    }
    if (offer(feature).value == null) {
      throw const FormatException('Unknown feature from the plugin');
    }
    return true;
  }

  Future<void> _ask(int attempt) async {
    final started = steadyNow();
    Object? said;
    Exception? failure;
    try {
      said = await _client.send('GET', _address);
    } on Exception catch (error) {
      if (attempt != _attempt) {
        return;
      }
      if (error is RequestRejected && (error.statusCode == 401 || error.statusCode == 403)) {
        current.value = null;
      }
      failure = error;
      if (!_isRefusal(error)) {
        _logger.debug('Nobody knows whether the server has the plugin: $error');
        _uncertain = error;
        return;
      }
    }
    if (attempt == _attempt) {
      final next = PluginAnswer.read(said);
      _uncertain = next != null || failure is RequestRejected && failure.statusCode == 404
          ? null
          : failure ?? const FormatException('Unknown answer from the plugin');
      // A broken answer cannot lift a limit or take away a plan that still applies without the server.
      if (_uncertain != null && answer.value?.offer(PluginFeature.limits)?.values['minutes'] is int) {
        return;
      }
      _askedAt = started;
      _receive(next);
    }
  }

  /// Whether something answered that is not the plugin. One that is there refuses nobody who is signed in.
  static bool _isRefusal(Exception error) => switch (error) {
    RequestRejected(:final isUnauthorized, :final isServerError) => !isUnauthorized && !isServerError,
    _ => error is FormatException,
  };

  /// Ask after every cut. The first line only needs to ask if nobody answered at startup.
  void _onLine(bool isConnected) {
    final missed = _isCut || _uncertain != null && !_isRefusal(_uncertain!);
    _isCut = !isConnected;
    if (isConnected && missed && _hasStarted) unawaited(ask());
  }

  void _receive(PluginAnswer? next) {
    current.value = next;
    if (isSameJson(next?.json, answer.value?.json)) {
      return;
    }

    if (_isKnown()) {
      unawaited(_store.write(_keyOf(_accountId), next == null ? null : jsonEncode(next.json)));
    }
    answer.value = next;
    for (final MapEntry(key: feature, value: offer) in [..._offers.entries]) {
      final now = next?.offer(feature);
      if (!isSameJson(now?.values, offer.value?.values)) {
        offer.value = now;
      }
    }
  }
}
