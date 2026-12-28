import 'dart:io';

import 'package:flutter/services.dart';

import '../platform.dart';
import '../shared/said_map.dart';

/// The address among the parameters that the app was started with. The TV hands a program all about its start in JSON, as one of its
/// [arguments]; when the app runs already, the program around it passes on what the TV says of the new start (`everyfin.cc`).
class WebosLinks implements AppLinks {
  WebosLinks({File? arguments}) : _arguments = arguments ?? File('/proc/self/cmdline');

  static const _starts = EventChannel('everyfin/starts');

  final File _arguments;

  @override
  Future<void> begin(void Function(String address) onOpen) async {
    void open(Object? parameters) {
      final wish = switch (parameters) {
        final Map<String, Object?> wish => wish,
        final String wish => readMap(wish),
        _ => const <String, Object?>{},
      };
      if (wish['contentTarget'] case final String address) {
        onOpen(address);
      }
    }

    void hear(String start) {
      final said = readMap(start);
      // The open webOS puts them beside what it says itself, and others under a name of their own.
      open(said['parameters'] ?? said);
    }

    (await _arguments.readAsString()).split('\x00').forEach(hear);
    _starts.receiveBroadcastStream().cast<String>().listen(hear);
  }
}
