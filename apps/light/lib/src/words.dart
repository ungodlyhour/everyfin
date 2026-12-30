import 'dart:convert';

const version = String.fromEnvironment('VERSION');
const appName = 'Everyfin';
final _words = jsonDecode(const String.fromEnvironment('WORDS')) as Map<String, dynamic>;

String t(String key, [Map<String, String> values = const {}]) =>
    (_words[key] as String).replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) => values[match[1]]!);

String timeOf(Duration time) => time.toString().split('.').first.replaceFirst(RegExp(r'^0:0?'), '');
