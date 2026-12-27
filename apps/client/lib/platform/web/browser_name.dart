/// What people call the browser with this [agent], and what it runs on, such as "Firefox on Windows". An iPad says that it is a
/// Mac, but has a screen for fingers.
String nameBrowser(String agent, {required bool hasTouch}) {
  final browser = _find(_browsers, agent) ?? 'Browser';
  final system = hasTouch && agent.contains('Macintosh') ? 'iPad' : _find(_systems, agent);
  return system == null ? browser : '$browser on $system';
}

/// Each of them names those that come after it as well.
const _browsers = {
  'Edg': 'Edge',
  'OPR/': 'Opera',
  'SamsungBrowser/': 'Samsung Internet',
  'Firefox/': 'Firefox',
  'FxiOS/': 'Firefox',
  'CriOS/': 'Chrome',
  'Chrome/': 'Chrome',
  'Safari/': 'Safari',
};

const _systems = {
  'iPhone': 'iPhone',
  'iPad': 'iPad',
  'Android': 'Android',
  'Windows': 'Windows',
  'CrOS': 'ChromeOS',
  'Macintosh': 'Mac',
  'Linux': 'Linux',
};

String? _find(Map<String, String> names, String agent) =>
    names.entries.where((name) => agent.contains(name.key)).map((name) => name.value).firstOrNull;
