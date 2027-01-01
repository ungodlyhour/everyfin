part of 'pages.dart';

typedef Place = ({String id, String name, void Function(Action back) open});

/// The horizontal line outlives the pages it previews. A menu, in contrast,
/// only opens on OK and leaves the last page underneath it.
class Places {
  Places(this.app, this.session, this.showHome) {
    tabs.addAll([
      (id: 'person', name: session.account.userName, open: app.people),
      (id: 'search', name: t('search'), open: (back) => app.searchPage(session, back)),
      (id: 'home', name: t('home'), open: (_) => showHome()),
      ..._libraries(),
      (id: 'favorites', name: t('favorites'), open: (back) => app.favorites(session, back)),
      (id: 'settings', name: t('settings'), open: (back) => app.settings(session, back)),
    ]);
  }

  final App app;
  final Session session;
  final Action showHome;
  static const home = 2;
  static const discover = 'discover';
  final tabs = <Place>[];
  Place? _live;
  _Bar? _mounted;

  Iterable<Place> _libraries() => [
    if (session.outside.hasPlace) (id: discover, name: t('discover'), open: (back) => app.discover(session, back)),
    for (final view in session.views.where(canBrowse))
      (id: view.id!, name: view.name ?? '', open: (back) => _visit(view, back)),
  ];

  void rearrange() {
    _arrange();
    _mounted?.rearrange();
  }

  void _arrange() {
    final showing = tabs[current].id;
    final focus = tabs[at].id;
    tabs.replaceRange(home + 1, tabs.length - 2, _libraries());
    if (_live case final live? when _showLive) tabs.insert(_liveIndex, live);
    int find(String id) => tabs.indexWhere((place) => place.id == id);
    current = find(showing);
    if (current < 0) current = home;
    at = find(focus);
    if (at < 0) at = current;
  }

  String get _names => [for (final place in tabs) '${place.id} ${place.name}'].join('\n');

  int current = home;
  int at = home;
  bool preview = false;
  bool down = false;

  /// Whether the remote is on the sofa. That stands between the face and the places, and is none of them.
  bool onSofa = false;

  /// Whether these are from last time. The server also answers people about a library who may no longer see it, so none of
  /// them opens before it has named them again.
  bool areKept = false;

  /// Opens the one that is chosen.
  void open() {
    if (_mounted case final bar? when areKept) return bar.mark();
    app.places = this;
    tabs[current].open(returnHome);
  }

  bool get _hasLiveLibrary => session.views.any((view) => view.collectionType == CollectionType.livetv);

  /// Begins with those of last time.
  void recall() {
    areKept = true;
    _live = _hasLiveLibrary ? app.livePlace(session) : null;
    rearrange();
  }

  /// The server has named the libraries. Somebody can have gone on to another place meanwhile.
  void confirm() {
    areKept = false;
    if (!_hasLiveLibrary) _live = null;
    final before = _names;
    _arrange();
    if (_names != before) _mounted?.rearrange();
    if (_mounted?.page case final page? when current != home) page.whenInFront(() => app._show(page, open));
  }

  void _visit(BaseItemDto view, Action back) {
    switch (view.collectionType) {
      case CollectionType.homevideos:
        app.photoLibrary(session, view, back);
      default:
        app.libraryPage(session, view, back);
    }
  }

  /// Opens the place with this [id], as if somebody had gone there along the bar.
  void go(String id) {
    final place = tabs.indexWhere((place) => place.id == id);
    if (place < 0) return;
    preview = false;
    current = at = place;
    open();
  }

  /// Opens the place once more, with the remote on the face. That has led to another page in between.
  void returnToFace() {
    preview = true;
    at = 0;
    open();
  }

  void returnHome() {
    preview = false;
    _mounted?.focused = false;
    current = at = home;
    open();
  }

  // A server can offer channels without a separate library. Once a library
  // has been offered, respect the person's choice to hide it.
  bool get _showLive => session.profile.user.value?.configuration?.myMediaExcludes.contains(_live?.id) != true;

  int get _liveIndex {
    final index = session.views.indexWhere((v) => v.collectionType == CollectionType.livetv);
    final between = session.views.take(max(index, 0)).where(canBrowse).length + (session.outside.hasPlace ? 1 : 0);
    return index < 0 ? tabs.length - 2 : home + 1 + between;
  }

  void showLive(Place? live) {
    final before = _live;
    _live = live;
    if (live == null) return before == null ? null : rearrange();
    if (before != null || !_showLive) return;
    final place = _liveIndex;
    if (current >= place) current++;
    if (at >= place) at++;
    tabs.insert(place, live);
    _mounted
      ?..insert(place)
      .._reveal();
  }

  _Bar mount(Page page) => _mounted = _Bar(this, page);
}

class _Bar {
  _Bar(this.places, this.page) {
    final line = add(page.root, 'navigation');
    _bar = add(line, 'bar');
    insert(0);
    _sofa = add(_bar, 'button symbol');
    add(_sofa, 'glyph sofa');
    _clip = add(_bar, 'places');
    _track = add(_clip, 'places-track');
    for (var i = 1; i < places.tabs.length; i++) {
      insert(i);
    }
    final left = add(line, 'time-left type-label');
    final unnoted = add(line, 'unnoted glyph visibilityOff');
    final clock = add(line, 'clock type-label');

    void note() {
      unnoted.concealed = !places.session.isUnnoted.value;
      _reveal();
    }

    /// Another time can be wider, which leaves another room for the places.
    void tick() {
      clock.textContent = places.session.preferences.hasClock.value ? formatTime(page.app.platform.clock.now()) : '';
      _reveal();
    }

    final minute = EveryMinute(page.app.platform.clock, tick);
    _stops = [
      _showTime(page, places.session, left),
      places.session.time.today.listen((_) => _reveal()),
      minute.stop,
      reading.listen((_) => tick()),
      places.session.preferences.hasClock.listen((_) => tick()),
      places.session.isUnnoted.listen((_) => note()),
      page.app.accounts.all.listen((_) {
        _showFace();
        _offerSofa();
      }),
      places.session.plugin.offer(PluginFeature.picks).listen((_) => _offerSofa()),
      places.session.profile.user.listen((_) => _offerSofa()),
      // A TV that sleeps keeps its timers waiting.
      places.session.isHidden.listen((isHidden) => isHidden ? null : minute.run()),
    ];
    note();
    tick();
    focused = places.preview;
    _offerSofa();
    if (focused) _select();
  }

  final Places places;
  final Page page;
  final buttons = <web.HTMLElement>[];
  late final web.HTMLElement _bar, _sofa, _clip, _track;
  late final List<Action> _stops;
  Timer? _change;
  web.HTMLElement? under;
  ({web.HTMLElement root, String? tag})? _face;
  bool focused = false;

  void insert(int i) {
    final place = places.tabs[i];
    final button = add(i == 0 ? _bar : _track, 'button', place.name);
    if (i < buttons.length) _track.insertBefore(button, buttons[i]);
    buttons.insert(i, button);
    if (i == 0) {
      button.classList.add('symbol');
      _showFace();
    } else if (i == 1 || i >= places.tabs.length - 2) {
      button.classList.add('symbol');
      final icon = i == 1
          ? 'search'
          : i == places.tabs.length - 1
          ? 'settings'
          : 'favorite';
      add(button, 'glyph $icon');
      button.setAttribute('data-$icon', '');
    } else if (place.id == Places.discover) {
      final waiting = places.session.outside.waiting;
      if (waiting > 0) add(button, 'tab-count', formatNumber(waiting));
    } else if (i > Places.home) {
      final view = places.session.views.where((v) => v.id == place.id).firstOrNull;
      button.setAttribute('data-library', view?.collectionType?.value ?? '');
    }
    if (i == places.current) button.classList.add('current');
  }

  void _showFace() {
    final tag = places.session.person.imageTag;
    if (buttons.isEmpty || _face?.tag == tag && _face != null) return;
    _face?.root.remove();
    _face = (root: avatar(buttons.first, places.session, places.session.account), tag: tag);
  }

  void rearrange() {
    for (final button in buttons.getRange(Places.home + 1, buttons.length - 2)) {
      button.remove();
    }
    buttons.removeRange(Places.home + 1, buttons.length - 2);
    for (var i = Places.home + 1; i < places.tabs.length - 2; i++) {
      insert(i);
    }
    _tellCurrent();
    _reveal();
    if (focused && page.bar == this && page.app.current == page) page.highlight(_chosen);
  }

  web.HTMLElement get _chosen => places.onSofa ? _sofa : buttons[places.at];

  bool get _hasSofa => _sofa.parentElement != null;

  void _offerSofa() {
    final isOffered = _offersPicks(places.session);
    if (isOffered == _hasSofa) return;
    isOffered ? _bar.insertBefore(_sofa, _clip) : _sofa.remove();
    if (places.onSofa) {
      places.onSofa = false;
      if (focused) _select();
    }
    _reveal();
  }

  void dispose() {
    places._mounted = null;
    for (final stop in _stops) {
      stop();
    }
    _change?.cancel();
  }

  void enter() {
    under = page.focus;
    focused = true;
    places
      ..onSofa = false
      ..at = places.current;
    _select();
  }

  void _select() {
    page.highlight(_chosen);
    _reveal();
  }

  /// Where there is no room for all places, the one somebody is on stands in the middle, or else the one that is open.
  /// The face before them stays where it is, and they stay while somebody is on that: ButtonRow in the client.
  void _reveal() {
    if (focused && places.at == 0) return;
    final button = buttons[focused ? places.at : places.current];
    final middle = button.offsetLeft + (button.offsetWidth - _clip.clientWidth) / 2;
    final offset = middle.clamp(0, max(0, _track.offsetWidth - _clip.clientWidth)).round();
    _track.style.transform = 'translateX(-${offset}px)';
  }

  void _show({required bool preview}) {
    final at = places.at;
    if (at == 0 || at == places.current) {
      if (!preview) {
        focused = places.preview = false;
        _reveal();
        page.select(under);
        if (!places.down) page.enterContent?.call();
        if (page.isA('home')) under?.classList.add('enlarged');
        page.goOn();
      }
      return;
    }
    places.current = at;
    focused = places.preview = preview;
    places.open();
  }

  void _tellCurrent() {
    for (final (i, button) in buttons.indexed) {
      button.classList.toggle('current', i == places.current);
    }
  }

  /// Another place is chosen now, on the same page.
  void mark() {
    _tellCurrent();
    _reveal();
    if (!focused) page.select(under);
  }

  /// Returns whether the key was for the sofa alone. From there everything else is as it is from the face.
  bool _pressSofa(Key key) {
    if (places.onSofa) {
      if (key == Key.ok) {
        page.app.pick(places.session, places.returnToFace);
        return true;
      }
      places.onSofa = false;
      if (key == Key.left) _select();
      return key == Key.left;
    }
    final leadsThere = key == Key.right && places.at == 0 || key == Key.left && places.at == 1;
    if (!leadsThere || !_hasSofa) return false;
    places
      ..onSofa = true
      ..at = 0;
    _select();
    return true;
  }

  /// The song stands after the last place. Whoever holds the key to get to that wants to stop there.
  bool get _leadsToSong => places.at == buttons.length - 1 && page.song != null && !page.app.isKeyHeld;

  bool press(Key key) {
    if (!focused) return false;
    _change?.cancel();
    if (_pressSofa(key)) return true;
    if (key == Key.back) {
      if (places.current == Places.home) {
        page.back();
      } else {
        places.returnHome();
      }
    } else if (key == Key.ok && places.at == 0) {
      page.app.offerPeople(page, places.returnToFace);
    } else if (key == Key.down || key == Key.ok) {
      places.down = key == Key.down;
      _show(preview: false);
    } else if (key == Key.up || key == Key.right && _leadsToSong) {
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

/// The [person] with the name and the face that they have by now. In a corner a sign says whether nothing is noted.
web.HTMLElement avatar(web.Element parent, Session session, Account person) {
  if (parent.classList.contains('corner')) {
    add(parent, 'unnoted glyph visibilityOff').concealed = !session.isUnnoted.value;
  }
  final now = session.platform.accounts.find(person.id) ?? person;
  return _faceOf(session.platform, parent, now, session.platform.accounts.addressesOf(now.serverId));
}

void _portrait(LightPlatform platform, web.Element face, JellyfinClient client, String user, String tag) =>
    _pictureAt(face, client.image.getUserImageUri(userId: user, tag: tag), platform.missedPictures);
