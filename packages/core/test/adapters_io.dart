import 'dart:io';

import 'package:core/core.dart';
import 'package:core/io.dart';

const Background testBackground = IsolateBackground();
const Inflater testInflater = ZLibInflater();

/// A file, from where the package lies.
String readFile(String path) => File(path).readAsStringSync();

void writeFile(String path, String text) => File(path).writeAsStringSync(text);

final bool isWritingKnown = Platform.environment['WRITE_KNOWN'] != null;

List<int> deflate(List<int> bytes, {bool isTight = true}) =>
    ZLibCodec(raw: true, level: isTight ? ZLibOption.defaultLevel : 0).encode(bytes);
