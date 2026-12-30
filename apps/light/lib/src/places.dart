part of 'pages.dart';

typedef Place = ({String name, void Function(Action back) open});

/// The horizontal line outlives the pages it previews. A menu, in contrast,
/// only opens on OK and leaves the last page underneath it.
class Places {
  Places(this.app, this.session, this.showHome) {
    tabs.addAll([
      (name: session.account.userName, open: app.people),
      (name: t('search'), open: (back) => app.searchPage(session, back)),
      (name: t('home'), open: (_) => showHome()),
      for (final view in session.views.where(_canVisit)) (name: view.name ?? '', open: (back) => _visit(view, back)),
      (name: t('favorites'), open: (back) => app.favorites(session, back)),
      (name: t('settings'), open: (back) => app.settings(session, back)),
    ]);
  }

  final App app;
  final Session session;
  final Action showHome;
  static const home = 2;
  final tabs = <Place>[];
  int current = home;
  int at = home;
  bool preview = false;
  bool down = false;

  bool _canVisit(BaseItemDto view) =>
      canBrowse(view) ||
      view.id != null &&
          (view.collectionType == CollectionType.boxsets || view.collectionType == CollectionType.playlists);

  void _visit(BaseItemDto view, Action back) {
    switch (view.collectionType) {
      case CollectionType.boxsets || CollectionType.playlists:
        app.placeLibrary(session, view, back);
      case CollectionType.music:
        app.musicSuggestions(session, view, back);
      case CollectionType.unknown || null when session.profile.policy?.enableLiveTvAccess == true:
        app.load(() => session.isRecordingFolder(view.id!), (recordings) {
          if (recordings) {
            app.placeLibrary(session, view, back);
          } else {
            app.libraryPage(session, view, back);
          }
        }, back);
      default:
        app.libraryPage(session, view, back);
    }
  }

  void returnHome() {
    preview = false;
    current = at = home;
    showHome();
  }

  void addLive(Place live) {
    final index = session.views.indexWhere((v) => v.collectionType == CollectionType.livetv);
    final place = index < 0 ? tabs.length - 2 : home + 1 + session.views.take(index).where(_canVisit).length;
    if (current >= place) current++;
    if (at >= place) at++;
    tabs.insert(place, live);
    app.current?.bar?.insert(place);
  }

  _Bar mount(Page page) => _Bar(this, page);
}

class _Bar {
  _Bar(this.places, this.page) {
    final line = add(page.root, 'navigation');
    final clip = add(line, 'places');
    track = add(clip, 'bar');
    for (var i = 0; i < places.tabs.length; i++) {
      insert(i);
    }
    final clock = add(line, 'clock type-label');
    void tick() {
      clock.textContent = formatTime(page.app.platform.clock.now());
    }

    tick();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => tick());
    focused = places.preview;
    if (focused) _select();
  }

  final Places places;
  final Page page;
  final buttons = <web.HTMLElement>[];
  late final web.HTMLElement track;
  late final Timer _minute;
  Timer? _change;
  web.HTMLElement? under;
  bool focused = false;
  int offset = 0;

  void insert(int i) {
    final place = places.tabs[i];
    final button = add(track, 'button', place.name);
    if (i < buttons.length) track.insertBefore(button, buttons[i]);
    buttons.insert(i, button);
    if (i == 0) {
      button.classList.add('symbol');
      avatar(button, places.session, places.session.account);
    } else if (i == 1 || i >= places.tabs.length - 2) {
      button.classList.add('symbol');
      final icon = i == 1
          ? 'search'
          : i == places.tabs.length - 1
          ? 'settings'
          : 'favorite';
      add(button, 'glyph $icon');
      button.setAttribute('data-$icon', '');
    } else if (i > Places.home) {
      final view = places.session.views.where((v) => v.name == place.name).firstOrNull;
      button.setAttribute('data-library', view?.collectionType?.value ?? '');
    }
    if (i == places.current && places.current == places.at) button.classList.add('current');
  }

  void dispose() {
    _minute.cancel();
    _change?.cancel();
  }

  void enter() {
    under = page.focus;
    focused = true;
    places.at = places.current;
    _select();
  }

  void _select() {
    final button = buttons[places.at];
    page.highlight(button);
    final width = track.parentElement!.clientWidth;
    final left = button.offsetLeft;
    final right = left + button.offsetWidth;
    if (left < offset) offset = left;
    if (right > offset + width) offset = right - width;
    track.style.transform = 'translateX(-${offset}px)';
  }

  void _show({required bool preview}) {
    final at = places.at;
    if (at == 0 || at == places.current) {
      if (!preview && under != null) {
        focused = places.preview = false;
        page.select(under);
        if (!places.down) page.enterContent?.call();
        if (places.current == Places.home) under?.classList.add('enlarged');
      }
      return;
    }
    places.current = at;
    places.preview = preview;
    places.tabs[at].open(places.returnHome);
  }

  bool press(Key key) {
    if (!focused) return false;
    _change?.cancel();
    if (key == Key.back) {
      if (places.current == Places.home) {
        page.back();
      } else {
        places.returnHome();
      }
    } else if (key == Key.ok && places.at == 0) {
      page.app.people(places.returnHome, over: page);
    } else if (key == Key.down || key == Key.ok) {
      places.down = key == Key.down;
      _show(preview: false);
    } else if (key == Key.up) {
      page.upToMusic();
    } else {
      places.at = (places.at + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1);
      _select();
      if (places.at != 0 && places.at != places.current) {
        _change = Timer(delay('backdropDelay'), () => _show(preview: true));
      }
    }
    return true;
  }
}

void avatar(web.Element parent, Session session, Account person) {
  final face = add(parent, 'avatar')..setAttribute('data-initial', String.fromCharCodes(person.userName.runes.take(1)));
  if (person.imageTag case final tag?) {
    _portrait(face, session.client, person.userId, tag);
  }
}

void _portrait(web.Element face, JellyfinClient client, String user, String tag) {
  final image = add(face, 'art', null, 'img') as web.HTMLImageElement;
  image.onerror = ((web.Event _) => image.remove()).toJS;
  image.src = client.image.getUserImageUri(userId: user, tag: tag).toString();
}
