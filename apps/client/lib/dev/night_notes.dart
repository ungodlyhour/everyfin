import 'dart:io';

import '../logger.dart';
import '../platform/platform.dart';

/// All that the app logs, with the time, in a file on a phone: when it was begun, what it asked servers and what came of that. For a
/// night in which nobody is there to look, and the bridge may not be either. Only in builds with that, whose `night` reads it.
/// `Notes.kt` and `Notes.swift` write into it as well once it is there: when the system began the app, and why it ended that.
abstract final class NightNotes {
  static const _most = 1 << 20;
  static File? _file;

  /// Nothing happens where nobody takes titles along.
  static Future<void> begin(ClientPlatform platform, ClientLogger logger) async {
    final places = await platform.titles?.findPlaces();
    if (places == null) {
      return;
    }

    final file = _file = File('${Directory(places.first.path).parent.path}/night.txt');
    if (file.existsSync() && file.lengthSync() > _most) {
      file.deleteSync();
    }
    _write('The app begins');
    logger.sinks.add(_write);
  }

  static void _write(String line) =>
      _file!.writeAsStringSync('${DateTime.now().toString().split('.').first} App: $line\n', mode: FileMode.append);

  static String read() => _file?.readAsStringSync() ?? '';
}
