part of 'pages.dart';

typedef _Season = ({BaseItemDto season, List<BaseItemDto> episodes});

extension SeasonPage on App {
  void season(Session session, BaseItemDto card, Action back) => load(
    () => session.details.loadSeason(card),
    (found) => _SeasonPlace(this, session, found, back).show(),
    back,
    meanwhile: () {
      final page = open('season', back);
      _SeasonPlace.split(page, session, card).wait();
      return page;
    },
  );
}

/// All episodes of one season with what they are about, starting at the one to watch: SeasonScreen in the client.
class _SeasonPlace {
  _SeasonPlace(this.app, this.session, this._found, this.back);

  final App app;
  final Session session;
  final Action back;
  _Season _found;
  late final _around = _DetailOutside(app, session, season);
  late int _revision = session.library.revision.value;
  late LastPlayed? _before = session.played;
  late _Split _split;
  late Page _page;
  late List<BaseItemDto> _episodes = _all;
  late int _index = max(0, _episodes.indexWhere((episode) => !episode.isPlayed && !episode.isMissing));
  late bool _isBeside = _episodes.isNotEmpty;
  int _option = 0;
  final _rows = Window<web.HTMLElement>();

  static _Split split(Page page, Session session, BaseItemDto season, [List<String> facts = const []]) => _Split(
    page,
    session,
    art: season.poster,
    icon: 'series',
    shape: 'splitPoster',
    kicker: season.seriesName,
    title: season.name,
    facts: [?season.productionYear?.toString(), ...facts].join(' · '),
  );

  BaseItemDto get season => _found.season;
  int get _step => heightOf('episode') + size('listExtra');

  /// With those that are on their way where they belong.
  List<BaseItemDto> get _all => _around.withThoseComing(_found.episodes, season.indexNumber);

  void show() {
    final change = session.library.change;
    _found = (season: change.applyTo(season), episodes: [..._found.episodes.map(change.applyTo)]);
    _take(_all);
    if (session.played != _before) {
      _before = session.played;
      _index = _before?.placeIn(_episodes) ?? _index;
    }
    final page = _page = app.open('season', back);
    _split = split(page, session, season, [
      plural('episode_count', _episodes.where((episode) => !episode.isComing).length),
    ]);
    _addOptions();
    _option = min(_option, _split.options.length - 1);
    if (_episodes.isEmpty) _split.tell(t('library_empty'));
    page
      ..press = _press
      ..hold = (() => _openMenu(_episodes[_index]))
      ..control = (request) {
        if (request.isPlay) app.playCard(session, _isBeside ? _episodes[_index] : season, show);
      }
      ..leave = () {
        _around.close();
        _rows.clear((row) => row.remove());
      };
    _draw();
    _around
      ..follow(page, isDown: () => false, onChange: _tell, onRefresh: _tell)
      ..ready();
    if (_revision != session.library.revision.value) unawaited(_renew());
  }

  void _addOptions() {
    if (session.profile.canPlayMedia && _episodes.any((episode) => episode.canPlay)) {
      _split
        ..option('play', t('play'), () => app.playCard(session, season, show))
        ..option('shuffle', t('shuffle'), () => app.playList(session, season, show, shuffle: true));
    }
    _split.option(
      season.isPlayed ? 'watched' : 'check',
      season.isPlayed ? t('mark_unwatched') : t('mark_watched'),
      () => unawaited(_alter(_page, () => session.library.setPlayed(season.id!, isPlayed: !season.isPlayed), show)),
    );
    if (season.overview?.isNotEmpty ?? false) _split.option('info', t('about_more'), () => app.about(season, show));
    _split.option(
      'more',
      t('more'),
      () =>
          app.itemMenu(session, season, show, pageId: season.id, special: [app.favoriteChoice(session, season, show)]),
    );
  }

  /// The highlight stays on its episode, also where that has another place now.
  void _take(List<BaseItemDto> latest) {
    final current = _episodes.elementAtOrNull(_index)?.id;
    _episodes = latest;
    final moved = current == null ? -1 : latest.indexWhere((episode) => episode.id == current);
    _index = moved < 0 ? _index.clamp(0, max(0, latest.length - 1)) : moved;
  }

  /// What is on its way has changed, or what is to be said of it.
  void _tell() {
    final latest = _all;
    if (latest.length == _episodes.length && !latest.any((episode) => episode.isComing)) return;
    _take(latest);
    _rows.clear((row) => row.remove());
    _draw();
  }

  web.HTMLElement _newRow(int index) {
    final episode = _episodes[index];
    final coming = _around.comingOf(episode);
    final caption = captionListed(episode, session.platform.clock.now(), coming: coming);
    return _split.row(
      episode,
      art: episode.wide,
      shape: (width: widthOf('episode'), height: heightOf('episode')),
      title: caption.title,
      detail: caption.detail,
      story: episode.overview,
      coming: coming,
    )..style.top = '${index * _step}px';
  }

  void _draw({bool moving = false}) {
    final strip = _split.scroll(_index, count: _episodes.length, step: _step);
    _rows.show(strip.kept, _newRow, (row) => row.remove());
    _split.loadCovers(moving: moving);
    _page.select(_isBeside ? _rows[_index] : _split.reveal(_option));
  }

  void _press(Key key) {
    switch (key) {
      case Key.back:
        return back();
      case Key.ok when _isBeside:
        final episode = _episodes[_index];
        return episode.isComing ? _openMenu(episode) : app.title(session, episode, show);
      case Key.ok:
        return _split.options[_option].invoke();
      case Key.left:
        _isBeside = false;
      case Key.right when _episodes.isNotEmpty:
        _isBeside = true;
      case Key.up when (_isBeside ? _index : _option) == 0:
        return _page.upToMusic();
      case Key.up || Key.down:
        final by = key == Key.up ? -1 : 1;
        if (_isBeside) {
          _index = min(_index + by, _episodes.length - 1);
        } else {
          _option = min(_option + by, _split.options.length - 1);
        }
      case Key.right:
        break;
    }
    _draw(moving: true);
  }

  void _openMenu(BaseItemDto episode) =>
      episode.isComing ? _around.tellComing(episode) : app.itemMenu(session, episode, show);

  /// What somebody did elsewhere. The page stays as it is until that has come.
  Future<void> _renew() async {
    final page = _page;
    final revision = session.library.revision.value;
    try {
      final found = await session.details.loadSeason(season);
      page.whenInFront(() {
        _found = found;
        _revision = revision;
        show();
      });
    } on Exception catch (error) {
      session.platform.log.debug('Could not renew the page of a season: $error');
    }
  }
}
