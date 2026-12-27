import 'package:client/platform/web/browser_clock.dart';
import 'package:client/platform/web/browser_name.dart';
import 'package:client/platform/web/server_around.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rests while the computer sleeps.
class _Watch extends Stopwatch {
  @override
  Duration elapsed = Duration.zero;
}

void main() {
  group('BrowserClock', () {
    late _Watch watch;
    late DateTime time;
    late BrowserClock sut;

    setUp(() {
      watch = _Watch();
      time = DateTime(2026, 12, 22, 20);
      sut = BrowserClock(now: () => time, watch: watch);
      expect(sut.uptime, Duration.zero);
    });

    void pass(Duration duration, {Duration slept = Duration.zero}) {
      watch.elapsed += duration;
      time = time.add(duration + slept);
    }

    test('goes on while the computer sleeps', () {
      pass(const Duration(minutes: 1), slept: const Duration(hours: 8));
      expect(sut.uptime, const Duration(hours: 8, minutes: 1));

      pass(const Duration(minutes: 1));
      expect(sut.uptime, const Duration(hours: 8, minutes: 2));
    });

    test('goes on evenly when someone sets the time back', () {
      time = time.subtract(const Duration(hours: 1));
      pass(const Duration(minutes: 1));
      expect(sut.uptime, const Duration(minutes: 1));

      pass(const Duration(minutes: 1), slept: const Duration(minutes: 5));
      expect(sut.uptime, const Duration(minutes: 7));
    });
  });

  group('the name of a browser', () {
    const agents = {
      'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36':
          'Chrome on Linux',
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Safari/537.36 Edg/156.0.0.0':
          'Edge on Windows',
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:162.0) Gecko/20100101 Firefox/162.0': 'Firefox on Windows',
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/27.2 Safari/605.1.15':
          'Safari on Mac',
      'Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/156.0.0.0 Mobile Safari/537.36':
          'Chrome on Android',
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/156.0.0.0 Mobile/15E148 Safari/604.1':
          'Chrome on iPhone',
      'Something else': 'Browser',
    };
    agents.forEach((agent, name) => test(name, () => expect(nameBrowser(agent, hasTouch: false), name)));

    test('an iPad says that it is a Mac', () {
      final mac = agents.keys.firstWhere((agent) => agent.contains('Macintosh'));
      expect(nameBrowser(mac, hasTouch: true), 'Safari on iPad');
    });
  });

  group('the server around a page', () {
    const pages = {
      'http://tv.local:8096/everyfin/': 'http://tv.local:8096',
      'https://home.example/everyfin/index.html?js#title/1/2': 'https://home.example',
      'https://home.example/jellyfin/everyfin/': 'https://home.example/jellyfin',
      'https://home.example/': null,
      'https://home.example/index.html': null,
    };
    pages.forEach((page, server) => test(page, () => expect(serverAround(Uri.parse(page))?.toString(), server)));
  });

  test('each server at one address has a store of its own, whatever stands behind the page', () {
    const pages = [
      'https://home.example/one/everyfin/',
      'https://home.example/one/everyfin/index.html?js#title/1/2',
      'https://home.example/two/everyfin/',
      'https://home.example/everyfin/',
    ];

    expect(pages.map((page) => nameOfStore(Uri.parse(page))), [
      'everyfin:/one/everyfin/',
      'everyfin:/one/everyfin/',
      'everyfin:/two/everyfin/',
      'everyfin:/everyfin/',
    ]);
  });
}
