import 'package:flutter/services.dart';

import '../platform.dart';

/// The other one of our two apps on this phone, reached through `Sibling.kt`.
class AndroidSibling implements Sibling {
  const AndroidSibling();

  static const _channel = MethodChannel('client/sibling');

  @override
  Future<void> begin(void Function(String word) onWord) async {
    _channel.setMethodCallHandler((call) async => onWord(call.arguments as String));
    if (await _channel.invokeMethod<String>('begin') case final String first) {
      onWord(first);
    }
  }

  @override
  Future<SiblingState> find() async => SiblingState.values.byName((await _channel.invokeMethod<String>('find'))!);

  @override
  Future<bool> say(String word) async => (await _channel.invokeMethod<bool>('say', word))!;

  @override
  Future<bool> isMissed() async => (await _channel.invokeMethod<bool>('isMissed'))!;
}
