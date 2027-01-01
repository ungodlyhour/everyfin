part of 'pages.dart';

typedef _Season = ({BaseItemDto season, List<BaseItemDto> episodes});

extension SeasonPage on App {
  void season(Session session, BaseItemDto card, Action back) => load(
    () => _Latest.load(session, () => session.details.loadSeason(card)),
    (latest) => _SeasonPlace(this, session, latest, back).show(),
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
  _SeasonPlace(this.app, this.session, this._latest, this.back);

  final App app;
  final Session session;
  final Action back;
  final _Latest<_Season> _latest;
  late final _around = _DetailOutside(app, session, season);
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

  BaseItemDto get season => _latest.found.season;
  int get _step => heightOf('episode') + size('listExtra');

  /// With those that are on their way where they belong.
  List<BaseItemDto> get _all => _around.withThoseComing(_latest.found.episodes, season.indexNumber);

  void show() {
    _latest.resume(_mark);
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
    final stop = _latest.follow(
      page,
      mark: _mark,
      say: (found) => [_visible(found.season), ...found.episodes.map(_visible)],
      show: show,
    );
    page
      ..resume = show
      ..press = _press
      ..hold = (() => _openMenu(_episodes[_index]))
      ..control = (request) {
        if (request.isPlay) app.playCard(session, _isBeside ? _episodes[_index] : season, show);
      }
      ..leave = () {
        stop();
        _around.close();
        _rows.clear((row) => row.remove());
      };
    _draw();
    _around
      ..follow(page, isDown: () => false, onChange: _tell, onRefresh: _tell)
      ..ready();
  }

  static _Season _mark(_Season found, LibraryChange change) =>
      (season: change.applyTo(found.season), episodes: [...found.episodes.map(change.applyTo)]);

  void _addOptions() {
    if (session.profile.canPlayMedia && _episodes.any((episode) => episode.canPlay)) {
      _split
        ..option('play', t('play'), () => app.playCard(session, season, show))
        ..option('shuffle', t('shuffle'), () => app.playList(session, season, show, shuffle: true));
    }
    _split.option(
      season.isPlayed ? 'watched' : 'check',
      season.isPlayed ? t('mark_unwatched') : t('mark_watched'),
      () => unawaited(_attempt(_page, () => session.library.setPlayed(season.id!, isPlayed: !season.isPlayed))),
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
    if (latest.isEmpty) _isBeside = false;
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
}
