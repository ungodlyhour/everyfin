import 'dart:convert';

import 'package:core/words.dart';

export 'package:core/format.dart';
export 'package:core/words.dart' show t, plural, formatNumber, reading;

const version = String.fromEnvironment('VERSION');
const appName = 'Everyfin';

void loadWords() {
  english = (jsonDecode(const String.fromEnvironment('WORDS')) as Map<String, dynamic>).cast<String, String>();
}
