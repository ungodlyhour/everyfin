import 'dart:async';
import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter/services.dart';

/// Google's code for casting, see `GoogleLine.kt`. Nothing of it is loaded before the first of these is asked for.
class HostGoogleCast implements GoogleCast {
  HostGoogleCast() {
    _channel.setMethodCallHandler((call) async => _session?._hear(call));
  }

  static const _channel = MethodChannel('client/google_cast');
  static const _devices = EventChannel('client/google_cast_search');

  /// The page, and all that this speaks.
  static const _words = [
    everyfinCastPage,
    [mediaNamespace, everyfinNamespace],
  ];

  _HostSession? _session;

  @override
  String get page => everyfinCastPage;

  @override
  Stream<List<CastNeighbour>> search() => _devices
      .receiveBroadcastStream(_words)
      .map((devices) => [for (final device in devices as List<Object?>) ?_read(device! as Map<Object?, Object?>)]);

  static CastNeighbour? _read(Map<Object?, Object?> device) => switch (device) {
    {'id': final String id, 'name': final String name, 'model': final String model, 'address': final String address} =>
      (
        id: id,
        name: name.isEmpty ? model : name,
        model: model,
        address: address,
        port: device['port']! as int,
        hasPicture: device['hasPicture']! as bool,
        fcast: null,
        playing: '',
      ),
    _ => null,
  };

  @override
  Future<void> find(CastNeighbour device, {required Duration limit}) =>
      _ask('find', {'page': _words, 'id': device.id, 'limit': limit.inMilliseconds});

  @override
  Future<GoogleSession> start(
    CastNeighbour device, {
    required Duration limit,
    required void Function(CastSaying said) onSaid,
    required void Function(CastChange change) onChanged,
  }) async {
    final session = _session = _HostSession(this, onSaid: onSaid, onChanged: onChanged);
    final begun = await _call<Map<Object?, Object?>>('start', {'id': device.id, 'limit': limit.inMilliseconds});
    if (begun == null || _session != session) {
      session._forget();
      throw const CastFailure(CastFailureKind.refused, 'Google does not get to our page there');
    }

    return session
      ..wasThere = begun['wasThere']! as bool
      ..volume = _readLoudness(begun['loudness'] as Map<Object?, Object?>?);
  }

  static CastLoudness? _readLoudness(Map<Object?, Object?>? said) =>
      said == null ? null : (level: said['level']! as double, isMuted: said['isMuted']! as bool);

  @override
  Future<void> quit() => _call('quit');

  static Future<void> _ask(String what, [Object? how]) async {
    if (await _call<bool>(what, how) != true) {
      throw CastFailure(CastFailureKind.refused, 'Google says no to $what');
    }
  }

  /// An error is a no like any other. Android has written it down by then.
  static Future<T?> _call<T>(String what, [Object? how]) async {
    try {
      return await _channel.invokeMethod<T>(what, how);
    } on PlatformException {
      return null;
    }
  }
}

class _HostSession implements GoogleSession {
  _HostSession(
    this._host, {
    required void Function(CastSaying said) onSaid,
    required void Function(CastChange change) onChanged,
  }) : _onSaid = onSaid,
       _onChanged = onChanged;

  final HostGoogleCast _host;
  final void Function(CastSaying said) _onSaid;
  final void Function(CastChange change) _onChanged;
  @override
  bool wasThere = false;

  @override
  CastLoudness? volume;

  void _hear(MethodCall call) {
    switch (call.method) {
      case 'said':
        final said = call.arguments as Map<Object?, Object?>;
        _onSaid((namespace: said['namespace']! as String, words: _parse(said['words']! as String)));
      case 'loudness':
        volume = HostGoogleCast._readLoudness(call.arguments as Map<Object?, Object?>);
        _onChanged(CastChange.volume);
      case 'change':
        _onChanged(CastChange.values.byName(call.arguments as String));
    }
  }

  /// Anybody in the network can say anything to a page, and has it say that on.
  static Json? _parse(String text) {
    try {
      final words = jsonDecode(text);
      return words is Json ? words : null;
    } on FormatException {
      return null;
    }
  }

  /// Google's code only knows the last session, so none of those before it may say anything to that.
  Future<void> _ask(String what, [Object? how]) => _host._session == this
      ? HostGoogleCast._ask(what, how)
      : Future.error(const CastFailure(CastFailureKind.refused, 'The page is let go of'));

  @override
  Future<void> say(String namespace, Json words) => _ask('say', {'namespace': namespace, 'words': jsonEncode(words)});

  @override
  Future<void> setVolume(double level) => _ask('setVolume', level);

  @override
  Future<void> setMuted({required bool isMuted}) => _ask('setMuted', isMuted);

  @override
  Future<void> end() => _ask('end').whenComplete(_forget);

  @override
  void leave() {
    if (_forget()) {
      unawaited(HostGoogleCast._call('leave'));
    }
  }

  /// Whether it was the last one.
  bool _forget() {
    final isLast = _host._session == this;
    isLast ? _host._session = null : null;
    return isLast;
  }
}
