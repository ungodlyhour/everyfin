part of 'pages.dart';

extension SimpleTitles on App {
  /// Opens a title with large buttons. Returns whether there is such a page for it: a channel goes on at once.
  bool openSimply(Session session, BaseItemDto item, Action back) {
    if (item.isTvChannel) {
      unawaited(tryStart(session, item, back));
      return true;
    }
    if (!hasSimpleTitle(item)) return false;
    _SimpleTitle(this, session, item, back).show();
    return true;
  }
}

/// Why nothing came, and a button to try again.
web.HTMLElement _sign(web.Element parent, Object failure) {
  final sign = add(parent, 'large-failure');
  add(sign, 'glyph error');
  add(sign, 'type-heading', problem(failure));
  return add(sign, 'button', t('try_again'));
}

/// What it is, and what can be done with it: SimpleTitle in the client.
class _SimpleTitle {
  _SimpleTitle(this.app, this.session, this.item, this.back);

  final App app;
  final Session session;
  final Action back;

  /// What is known from the card at first.
  BaseItemDto item;
  bool _isWhole = false;
  int? _at;

  void show() {
    final page = app.open('simple-title', back);
    web.HTMLElement? words;
    web.HTMLImageElement? image;
    Artwork? shown;
    final shade = add(page.root, 'title-shade');
    final column = add(page.root, 'title-column');
    final buttons = _LargeButtons(page, column, at: _at);
    void draw() {
      final art = item.backdrop ?? item.wide ?? item.poster;
      if (art != null && art != shown) {
        shown = art;
        image?.removeAttribute('src');
        image?.remove();
        image = picture(page.root, art, session, pixels(widthOf('canvas')), pixels(heightOf('canvas')));
        page.root.insertBefore(image!, shade);
      }
      words?.remove();
      final about = words = add(column, 'title-words');
      column.insertBefore(about, buttons.root);
      add(about, 'title-name type-simpleTitle', item.name ?? '');
      if (describeSimply(item) case final facts when facts.isNotEmpty) add(about, 'type-simpleFacts', facts);
      if (item.overview case final overview? when overview.isNotEmpty) {
        final text = add(about, 'title-story type-simpleStory');
        final above = text.offsetTop - (about.firstElementChild! as web.HTMLElement).offsetTop;
        final lines = (about.clientHeight - above) ~/ size('storyLine');
        text.style.setProperty('-webkit-line-clamp', '${lines.clamp(1, size('storyLines'))}');
        text.textContent = overview;
      }
      buttons.draw([
        _large(describeStart(item), () => app.tryStart(session, item, show), icon: 'play'),
        if (item.type == BaseItemKind.series) _large(t('episodes'), () => _Episodes(app, session, show, item).open()),
        _large(t('simple_keep'), () => _Keep(app, session, item, show).open(), icon: 'home'),
      ]);
    }

    void fail(Object error) {
      column.textContent = '';
      page.select(_sign(page.root, error));
      page.press = (key) {
        if (key == Key.back) return back();
        if (key == Key.ok) show();
      };
    }

    page
      ..press = (key) {
        if (key == Key.back) return back();
        if (!buttons.press(key) && key == Key.up) page.upToMusic();
      }
      ..control = (request) {
        if (request case ControlPress(button: ControlButton.play || ControlButton.playPause)) {
          unawaited(app.tryStart(session, item, show));
        }
      }
      ..leave = () {
        _at = buttons.at;
        image?.removeAttribute('src');
      };
    draw();
    buttons.enter();
    session.library
        .getItem(item.id!)
        .then(
          (latest) {
            item = latest;
            _isWhole = true;
            if (page.active) draw();
          },
          onError: (Object error) {
            if (page.active && !_isWhole) fail(error);
          },
        );
  }
}

/// The seasons as tabs, and the episodes of one below them. OK starts an episode at once.
class _Episodes extends _LargeList {
  _Episodes(super.app, super.session, super.back, this.series);

  final BaseItemDto series;
  List<BaseItemDto>? _seasons;
  String? _season;
  final _known = <String?, PagedList<BaseItemDto>>{};

  @override
  String get title => series.name ?? t('episodes');

  @override
  List<_Large> get tabs => [
    for (final season in _seasons ?? const <BaseItemDto>[])
      _large(
        season.name ?? t('season_named', {'number': season.indexNumber ?? 1}),
        () => unawaited(_show(season.id)),
        isOn: season.id == _season,
      ),
  ];

  void open() {
    isWaiting = true;
    show();
    unawaited(_find());
  }

  @override
  void retry() {
    failure = null;
    isWaiting = true;
    draw();
    unawaited(_seasons == null ? _find() : _show(_season));
  }

  Future<void> _find() async {
    try {
      final seasons = _seasons = await session.library.getSeasons(series.id!);
      _isBelow = seasons.isEmpty;
      await _show(seasons.firstOrNull?.id);
    } on Exception catch (error) {
      _fail(error);
    }
  }

  Future<void> _show(String? season) async {
    _season = season;
    items = _known[season];
    isWaiting = items == null;
    failure = null;
    draw();
    if (items != null) return;
    try {
      final all = await session.library.getEpisodes(seriesId: series.id!, seasonId: season);
      _known[season] = PagedList.of([
        for (final episode in all)
          if (!episode.isMissing) episode,
      ]);
      if (_season != season) return;
      items = _known[season];
      isWaiting = false;
      draw();
    } on Exception catch (error) {
      if (_season == season) _fail(error);
    }
  }

  void _fail(Exception error) {
    isWaiting = false;
    failure = error;
    draw();
  }

  @override
  void choose(BaseItemDto item) => unawaited(app.tryStart(session, item, show));
}

/// Where to keep a title among the six places.
class _Keep {
  _Keep(this.app, this.session, this.item, this.back);

  final App app;
  final Session session;
  final BaseItemDto item;
  final Action back;
  late SimplePage? _shown = session.board.page?.isConfirmed == true ? session.board.page : null;
  bool _isSaving = false;
  late Page _page;
  late _SixPlaces _six;

  void open() {
    if (_shown != null) return _show();
    unawaited(
      app.load(session.simple.read, (page) {
        _shown = page;
        _show();
      }, back),
    );
  }

  void _show() {
    final page = _page = app.open('simple', back);
    _six = _SixPlaces(page, session, _Spot(), keeping: item, onSelect: _choose)..draw(_shown!);
    page
      ..press = (key) {
        key == Key.back ? back() : _six.press(key);
      }
      ..leave = _six.remove;
    _six.light();
  }

  void _choose(int number) {
    if (_isSaving) return;
    final old = _shown!.place(number);
    if (!old.makesRoomFor(item)) return unawaited(_put(number));
    _ask(
      _page,
      t('simple_keep'),
      detail: t('simple_replace', {'title': placeName(old, choosing: true)}),
      answers: [(t('keep'), () => _put(number)), (t('cancel'), () {})],
    );
  }

  Future<void> _put(int number) async {
    if (!session.simple.available) return app.startAgain();
    _isSaving = true;
    try {
      final next = await session.simple.put(_shown!, number, item.id!);
      if (!_page.active || !session.usesSimpleHome || !session.simple.isCurrent(next)) return;
      _shown = session.board.page = next;
      if (!next.conflict) return app.startAgain();
      _six
        ..draw(next)
        ..light();
      _notice(_page, _explain(const ChangedMeanwhile()));
    } on Exception catch (error) {
      if (_page.active) _notice(_page, _explain(error));
    } finally {
      _isSaving = false;
    }
  }
}
