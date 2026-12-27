import 'dart:typed_data';

import 'package:core/core.dart';

class MemoryFiles implements SpareFiles {
  final files = <String, Uint8List>{};

  /// What was read and written, in this order.
  final reads = <String>[];
  final writes = <String>[];

  @override
  Future<Uint8List?> read(String name) async {
    reads.add(name);
    return files[name];
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    writes.add(name);
    files[name] = bytes;
  }

  @override
  Future<void> keepOnly(Set<String> names) async => files.removeWhere((name, _) => !names.contains(name));
}
