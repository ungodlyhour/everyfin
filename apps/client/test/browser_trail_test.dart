import 'dart:async';

import 'package:client/platform/browser_page.dart';
import 'package:client/platform/web/browser_trail.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Entry = ({TrailMark? mark, String address});

/// The history of a tab, which moves a moment after it is told to. Before the app there was another page.
class _Tab implements TabHistory {
  final entries = <_Entry>[(mark: null, address: '')];
  int at = 0;

  /// How often somebody was led out of the app.
  int exits = 0;
  late void Function() _onMove;

  @override
  TrailMark? get mark => entries[at].mark;

  @override
  String get address => entries[at].address;

  @override
  void push(TrailMark mark, String address) {
    entries
      ..removeRange(at + 1, entries.length)
      ..add((mark: mark, address: address));
    at++;
  }

  @override
  void replace(TrailMark mark, String address) => entries[at] = (mark: mark, address: address);

  @override
  void go(int steps) => Timer.run(() => _move(steps));

  void _move(int steps) {
    if (at + steps < 0) {
      exits++;
    } else if (at + steps < entries.length) {
      at += steps;
      _onMove();
    }
  }

  @override
  set onMove(void Function() onMove) => _onMove = onMove;

  /// Somebody types an address into the line at the top.
  void type(String address) {
    entries
      ..removeRange(at + 1, entries.length)
      ..add((mark: null, address: address));
    at++;
    _onMove();
  }

  String get shown => '${[for (final entry in entries) entry.address]} at $at';
}

/// The app, with pages that are only an address.
class _App {
  _App({_Tab? tab}) : tab = tab ?? _Tab() {
    trail = BrowserTrail(this.tab, run: '${_runs++}');
    trail.begin(goBack: _goBack, open: opened.add);
  }

  static int _runs = 0;

  final _Tab tab;
  late final BrowserTrail trail;
  final opened = <String>[];
  final pages = <OpenPage>[];

  /// How often the page in front has another use for Back.
  int kept = 0;

  /// Whether the page in front asks first whether somebody means it.
  bool isAsking = false;

  void open(String address) {
    pages.add(OpenPage(key: Object(), address: address));
    show();
  }

  void show() => trail.show([...pages]);

  void press(String address) {
    trail.notePress();
    open(address);
  }

  void close([int count = 1]) {
    pages.removeRange(pages.length - count, pages.length);
    show();
  }

  Future<void> _goBack() async {
    await Future<void>.delayed(Duration.zero);
    if (kept > 0) {
      kept--;
    } else if (isAsking) {
      open('sure?');
    } else if (pages.length > 1) {
      close();
    }
  }

  Future<void> goInBrowser(int steps) async {
    tab.go(steps);
    await settle();
  }

  /// Counted in turns, because a busy PC can take any time for one.
  Future<void> settle() async {
    for (var turn = 0; turn < 30; turn++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  String get front => pages.last.address;
}

void main() {
  test('a page that a press opens is one more in the history', () {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..press('title/1/b');
    expect(app.tab.shown, '[, title/1/a, title/1/b] at 2');
  });

  test('going back in the browser closes the page in front', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a');
    await app.goInBrowser(-1);
    expect(app.front, '');
    expect(app.tab.at, 0);
  });

  test('several steps at once close as many pages', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..press('title/1/b')
      ..press('title/1/c');
    await app.goInBrowser(-3);
    expect(app.front, '');
  });

  test('two presses in a row do as well, while the first is still under way', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..press('title/1/b')
      ..press('title/1/c');
    app.tab
      ..go(-1)
      ..go(-1);
    await app.settle();
    expect(app.front, 'title/1/a');
    expect(app.tab.at, 1);
  });

  test('from the first page the browser leads out of the app', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a');
    await app.goInBrowser(-1);
    await app.goInBrowser(-1);
    expect(app.tab.exits, 1);
  });

  test('a page that is closed in the app is left in the browser too', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..close();
    await app.settle();
    expect(app.tab.at, 0);
    await app.goInBrowser(-1);
    expect(app.tab.exits, 1);
  });

  test('a page that hides something first closes all the same', () async {
    final app = _App()
      ..open('')
      ..press('title')
      ..press('film')
      ..kept = 2;

    await app.goInBrowser(-1);

    expect((app.pages.length, app.front), (2, 'title'));
    expect(app.tab.shown, '[, title, film] at 1');
  });

  test('a page that lets nobody go stays, and the browser with it', () async {
    final app = _App()
      ..open('')
      ..press('title')
      ..kept = 99;

    await app.goInBrowser(-1);

    expect(app.front, 'title');
    expect(app.tab.shown, '[, title] at 1');
  });

  test('a page that asks something first is not asked again', () async {
    final app = _App()
      ..open('')
      ..press('form')
      ..isAsking = true;

    await app.goInBrowser(-1);

    expect([for (final page in app.pages) page.address], ['', 'form', 'sure?']);
    expect(app.tab.at, 1);
  });

  test('a page in the place of another one takes its place in the browser', () {
    final app = _App()
      ..open('')
      ..press('title/1/a');
    app.pages.removeLast();
    app
      ..trail.notePress()
      ..open('title/1/b');
    expect(app.tab.shown, '[, title/1/b] at 1');
  });

  test('several that go for one that comes leave none behind', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..press('title/1/b');
    app.pages.removeRange(1, 3);
    app
      ..trail.notePress()
      ..open('title/1/c');
    await app.settle();
    expect(app.tab.at, 1);
    expect(app.tab.address, 'title/1/c');
  });

  test('the first page may change its address', () {
    final app = _App()..open('');
    app.pages[0] = OpenPage(key: app.pages.single.key, address: 'place/settings');
    app.show();
    expect(app.tab.shown, '[place/settings] at 0');
  });

  test('going forward opens the page again', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a');
    await app.goInBrowser(-1);
    await app.goInBrowser(1);
    expect(app.opened, ['title/1/a']);
    app.open('title/1/a');
    expect(app.tab.shown, '[, title/1/a] at 1');
    await app.goInBrowser(-1);
    expect(app.front, '');
  });

  test('going forward by several steps passes over a page until somebody goes back to it', () async {
    final app = _App()
      ..open('')
      ..press('place/films')
      ..press('title/1/a');
    await app.goInBrowser(-2);
    expect(app.front, '');

    await app.goInBrowser(2);
    expect(app.opened, ['title/1/a']);
    app.open('title/1/a');
    expect(app.tab.shown, '[, place/films, title/1/a] at 2');
    await app.goInBrowser(-1);

    expect(app.opened.last, 'place/films');
    app.open('place/films');
    expect((app.pages.length, app.tab.at), (2, 1));
  });

  test('going forward to what has no address leads back to where somebody is', () async {
    final app = _App()
      ..open('')
      ..press('');
    await app.goInBrowser(-1);
    await app.goInBrowser(1);
    expect(app.opened, isEmpty);
    expect(app.tab.at, 0);
  });

  test('whoever does not wait for the page ahead is where they are', () async {
    final app = _App()
      ..open('')
      ..press('title/1/gone');
    await app.goInBrowser(-1);
    await app.goInBrowser(1);
    app.trail.notePress();
    await app.settle();
    expect(app.tab.at, 0);
  });

  test('an address that somebody types is opened', () async {
    final app = _App()
      ..open('')
      ..press('title/1/a')
      ..tab.type('title/1/b');
    expect(app.opened, ['title/1/b']);
    app.open('title/1/b');
    expect(app.tab.shown, '[, title/1/a, title/1/b] at 2');
    await app.goInBrowser(-1);
    expect(app.front, 'title/1/a');
  });

  group('a start at an address', () {
    test('opens it, and keeps the address until it is there', () async {
      final app = _App(tab: _Tab()..entries[0] = (mark: null, address: 'title/1/a'));
      expect(app.opened, ['title/1/a']);
      app.open('');
      expect(app.tab.shown, '[title/1/a] at 0');
      app.open('title/1/a');
      expect(app.tab.shown, '[title/1/a] at 0', reason: 'browsers pass over what nobody has pressed for');
      app.trail.notePress();
      expect(app.tab.shown, '[, title/1/a] at 1');
      await app.goInBrowser(-1);
      expect(app.front, '');
    });

    test('forgets one that does not open as soon as somebody does something else', () {
      final app = _App(tab: _Tab()..entries[0] = (mark: null, address: 'title/1/gone'));
      app
        ..open('')
        ..trail.notePress();
      expect(app.tab.shown, '[] at 0');
    });
  });

  group('loaded anew', () {
    /// As deep in the history as before, with nothing else left.
    Future<_App> reload(_App before) async {
      await before.settle();
      return _App(tab: before.tab);
    }

    test('comes back to the page, and goes back from there', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('title/1/a'),
      );
      app
        ..open('')
        ..open('title/1/a');
      expect(app.tab.shown, '[, title/1/a] at 1');
      await app.goInBrowser(-1);
      expect(app.front, '');
      await app.goInBrowser(-1);
      expect(app.tab.exits, 1);
    });

    test('opens again what was below, one step after the other', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('place/films')
          ..press('title/1/a')
          ..press('title/1/b'),
      );
      app
        ..open('')
        ..open('title/1/b');
      expect(app.tab.shown, '[, place/films, title/1/a, title/1/b] at 3');

      await app.goInBrowser(-1);
      expect(app.opened.last, 'title/1/a');
      app.open('title/1/a');
      expect([for (final page in app.pages) page.address], ['', 'title/1/a']);
      await app.goInBrowser(-1);
      expect(app.opened.last, 'place/films');
      app.open('place/films');
      await app.goInBrowser(-1);

      expect((app.pages.length, app.front), (1, ''));
      expect(app.tab.shown, '[, place/films, title/1/a, title/1/b] at 0');
    });

    test('opens more over the page', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('place/films')
          ..press('title/1/a'),
      );
      app
        ..open('')
        ..open('title/1/a')
        ..press('title/1/b');
      expect(app.tab.shown, '[, place/films, title/1/a, title/1/b] at 3');

      await app.goInBrowser(-1);
      expect((app.pages.length, app.front), (2, 'title/1/a'));
    });

    test('goes to the first page at once when the app does', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('place/films')
          ..press('title/1/a'),
      );
      app
        ..open('')
        ..open('title/1/a')
        ..close();
      await app.settle();
      expect(app.tab.at, 0);
    });

    test('goes back once from the title of a film that was playing', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('title/1/a')
          ..press('title/1/a'),
      );
      app
        ..open('')
        ..open('title/1/a');
      await app.goInBrowser(-1);
      expect((app.pages.length, app.front, app.tab.at), (1, '', 0));
    });

    test('goes back by several steps at once', () async {
      final app = await reload(
        _App()
          ..open('')
          ..press('place/films')
          ..press('title/1/a'),
      );
      app
        ..open('')
        ..open('title/1/a');
      await app.goInBrowser(-2);
      expect((app.pages.length, app.front, app.tab.at), (1, '', 0));
    });
  });

  test('goes on when the browser does not do as it is told', () async {
    final tab = _Tab();
    final trail = BrowserTrail(tab, run: 'x', patience: const Duration(milliseconds: 5));
    tab.entries[0] = (mark: (place: 4, key: 'old'), address: '');
    trail
      ..begin(goBack: () async {}, open: (_) {})
      ..show([OpenPage(key: Object(), address: 'place/settings')]);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(tab.shown, '[place/settings] at 0');
  });
}
