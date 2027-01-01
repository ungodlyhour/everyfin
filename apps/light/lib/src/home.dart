part of 'pages.dart';

extension HomePage on App {
  void home(Session session) {
    final home = _Home(this, session);
    load(
      home.load,
      (_) => home._places.open(),
      () => people(askExit),
      describe: _explainStart,
      steps: (error) => [
        if (error case ServerUnreachable() || RequestRejected(isUnauthorized: true))
          (label: t('server_find'), icon: 'search', choose: () => findServer(session, startAgain)),
        (label: t('switch_person'), icon: 'switchPerson', choose: () => offerPeople(current!, startAgain)),
      ],
      meanwhile: session.recallViews() ? home.wait : null,
    );
  }
}

/// How long the server may take to name the libraries before those of last time are there. To draw them for less than that
/// would only hold up the first card on an old TV.
const keptPlacesPatience = Duration(milliseconds: 150);

/// The page that everything else comes back to. Its rows and the places above them outlive each visit.
class _Home {
  _Home(this._app, this._session);

  final App _app;
  final Session _session;
  late final Places _places = Places(_app, _session, show);
  late final _rows = _HomeRows(_session, resume: show);
  Page? _waiting;
  Timer? _patience;
  web.HTMLElement? _fins;
  (int, Typeface)? _drawnIn;
  (int, Typeface) get _look => (_session.preferences.zoom.value, _session.preferences.typeface.value);

  /// The places of last time above the fins, until the server has answered.
  Page wait() {
    _app.followOutside(_session);
    _places.recall();
    final page = _waiting = _app.open('loading', _app.askExit);
    _drawnIn = _look;
    _fins = waiting(page.root);
    _patience = Timer(keptPlacesPatience, () => page.bar = _places.mount(page));
    page.leave = _patience!.cancel;
    return page;
  }

  /// The page that has waited, as long as somebody is on it. To draw the places twice takes an old TV a while. Another
  /// device of this person can have changed the size or the typeface meanwhile, and then all of it is drawn anew.
  Page _begin() {
    final page = _waiting;
    _waiting = null;
    _patience?.cancel();
    if (page == null || page != _app.current || _app._below.isNotEmpty || _drawnIn != _look) {
      return _app.open('home', _app.askExit);
    }

    page.bar ??= _places.mount(page);
    _fins!.remove();
    page.root.className = 'home';
    _app._arrive();
    return page..isOnWay = false;
  }

  Future<void> load() async {
    await _session.loadHome(onViews: _places.confirm);
    if (_app.session != _session) return;
    _app.offerDiscover(_session, _places);
    // Give the rows and their covers the first connections. The person's last choices are already here while we check
    // for newer ones, and what changes elsewhere only matters from then on.
    Timer.run(() => unawaited(_session.syncSettings().whenComplete(_session.hear)));
    Timer.run(() => _app._pickAsWished(_session, _places.returnHome));
  }

  void show() {
    if (_places.areKept) return _app.home(_session);
    final page = _begin();
    final spotlight = _Spotlight(page, _session);
    _rows.onHighlight = spotlight.follow;
    page
      ..press = (key) {
        if (!_rows.press(key) && key == Key.up) page.upToMusic();
        if (page.active) _rows.holdRequests();
      }
      ..hold = _rows.hold
      ..control = _rows.control;
    // What is on now moves on while nobody touches anything.
    final minutes = Timer.periodic(programmeTick, (_) {
      _session.home.renew();
      _rows.refresh();
    });

    /// Another device of this person can have changed the size and the typeface. Both come at once.
    var isDue = false;
    void again() {
      if (_app.current != page || _app.music?.selected == true) {
        page.whenBrowsing = again;
        return;
      }

      _places.preview = page.bar!.focused;
      show();
    }

    void look() {
      if (isDue) return;
      isDue = true;
      scheduleMicrotask(() async {
        await write(_session.preferences.typeface.value);
        again();
      });
    }

    final stops = [
      minutes.cancel,
      _session.preferences.zoom.listen((_) => look()),
      _session.preferences.typeface.listen((_) => look()),
      _session.outside.requests.revision.listen((_) => _rows.refresh()),
    ];
    page.leave = () {
      for (final stop in stops) {
        stop();
      }
      _rows.close();
      _rows.holdRequests();
      spotlight.dispose();
    };
    _rows.open(page);
    if (_places._live == null || !_session.hasChannels) unawaited(_app.offerLive(_session, page, _places));
    if (const String.fromEnvironment('MEASURE') != '') _mark('home');
  }
}

class _Heading {
  _Heading(web.Element page) : root = add(page, 'spotlight');
  final web.HTMLElement root;
  late final title = add(root, 'heading type-display');
  late final subtitle = add(root, 'second type-heading');
  late final line = add(root, 'facts type-fact');
  late final overview = add(root, 'overview type-body');

  /// A [summary] takes the place of what the title is about, and [facts] that of all that is known.
  void update(BaseItemDto item, Session session, {String? summary, List<ShortFact>? facts}) {
    final episode = item.type == BaseItemKind.episode;
    final name = (episode ? item.seriesName : null) ?? item.name ?? '';
    title.textContent = name;
    final second = episode
        ? item.name
        : item.isMusic
        ? [item.artistLine, if (item.isSong) ?item.album].where((s) => s.isNotEmpty).join('  ·  ')
        : item.episodeTitle;
    subtitle.textContent = second ?? '';
    line.textContent = '';
    _writeFacts(line, [
      if (item.isProgramme) ...[
        if (formatAiring(item, now: session.liveTv.now()) case final time?) ShortFact(time),
        if (item.channelName case final name?) ShortFact(name),
      ],
      ...facts ?? formatFacts(item),
    ]);
    final lines = size(second?.isNotEmpty ?? false ? 'summaryBelow' : 'summaryLines');
    overview.textContent = lines == 0 ? '' : plainText(summary ?? item.overview ?? '');
    overview.style.setProperty('-webkit-line-clamp', '$lines');
  }
}

void factsLine(web.Element head, List<ShortFact> facts) {
  if (facts.isEmpty) return;
  _writeFacts(add(head, 'facts type-fact'), facts);
}

void _writeFacts(web.HTMLElement line, List<ShortFact> facts) {
  for (final (i, fact) in facts.indexed) {
    if (i != 0) line.appendChild(web.Text('     '));
    if (fact.isRating) add(line, 'glyph star');
    line.appendChild(web.Text(fact.text));
  }
}

/// Decode at most one image at a time. If the highlight moved while it
/// decoded, only the last settled choice can replace the current picture.
class Backdrop {
  Backdrop(this.page, this.session) : root = add(page.root, 'backdrop') {
    page.backdrop = this;
  }

  final Page page;
  final Session session;
  final web.HTMLElement root;
  Timer? _rest;
  Artwork? _wanted, _shown;
  web.HTMLImageElement? _pending, _image;
  bool _isAtRest = false;

  void pause() {
    _rest?.cancel();
    _wanted = _shown;
  }

  void show(Artwork? art) {
    if (_wanted == art || !session.preferences.hasBackdrops.value) return;
    _wanted = art;
    _rest?.cancel();
    if (!_isCarried(art)) _rest = Timer(delay('backdropDelay'), _load);
  }

  /// Takes no memory as long as another one covers it.
  void rest() {
    _isAtRest = true;
    _rest?.cancel();
    _image?.remove();
    _letGo(_image);
    _image = null;
    _shown = null;
  }

  void wake() {
    if (!_isAtRest || !page.active) return;
    _isAtRest = false;
    unawaited(_load());
  }

  Uri? _uriOf(Artwork art) => readOutsideId(art.itemId) == null
      ? art.uriWithin(session.client, width: pixels(widthOf('backdrop')), height: pixels(heightOf('backdrop')))
      : null;

  /// Whether it was on the page before this one, and is on this from the beginning.
  bool _isCarried(Artwork? art) {
    final uri = art == null || _image != null ? null : _uriOf(art);
    final image = uri == null ? null : _carried.claim(uri);
    if (image == null) return false;
    _shown = art;
    root.appendChild(_image = image);
    return true;
  }

  Future<void> _load() async {
    final art = _wanted;
    if (art == _shown || _pending != null || !page.active) return;
    if (art == null) {
      _image?.remove();
      _image?.removeAttribute('src');
      _shown = null;
      return;
    }
    final image = _pending = web.HTMLImageElement();
    image.className = 'art';
    final uri = _uriOf(art);
    try {
      uri == null ? await session.outside.show(image, art, pixels(widthOf('backdrop'))) : image.src = '$uri';
      await image.decode().toDart;
      if (page.active && art == _wanted) {
        _image?.remove();
        _image?.removeAttribute('src');
        _image = image;
        _shown = art;
        root.appendChild(image);
      }
    } catch (error) {
      // A missing backdrop must not hide the rows.
      if (uri == null && error is! ServerUnreachable) return;
      final missed = session.platform.missedPictures;
      missed.add(root, () async {
        if (art == _wanted && (uri == null || await missed.isThere(uri))) unawaited(_load());
      });
    } finally {
      if (_image != image) image.removeAttribute('src');
      _pending = null;
      if (page.active && art != _wanted && _rest?.isActive != true) unawaited(_load());
    }
  }

  void dispose() {
    _rest?.cancel();
    _pending?.removeAttribute('src');
    _letGo(_image);
    root.remove();
  }
}
