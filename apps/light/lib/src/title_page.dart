part of 'pages.dart';

typedef _GoOn = ({BaseItemDto item, Duration position});

/// The page of a film, an episode, a series or a video: DetailsScreen in the client.
class _TitlePage {
  /// The [_card] is what is known from the start.
  _TitlePage(this.app, this.session, this._card, this.back);

  final App app;
  final Session session;
  final Action back;
  final BaseItemDto _card;
  late ItemDetails _details = ItemDetails(item: _card, version: _card);

  /// The version chosen here. Null leaves it to the server.
  String? _versionId;
  late final _tracks = TracksAhead(session.player);
  late final _around = _DetailOutside(app, session, _item);

  RelatedItems? _related;
  List<BaseItemDto>? _seasons;

  /// The season somebody went to. Null for the one of the episode to watch.
  String? _seasonId;

  /// The season that the row of episodes is for. Those are null until they have come.
  String? _listed;
  List<BaseItemDto>? _episodes;
  Exception? _failure;

  /// The episode somebody was on in each season, to come back to it. Until then it is the one to watch.
  final _places = <String, String>{};

  /// What was played here or elsewhere before this page opened, and what from it.
  late LastPlayed? _before = session.played;
  LastPlayed? _last;

  /// The same until the server has said how things stand since.
  LastPlayed? _unsaid;
  late int _revision = session.library.revision.value;

  /// The latest requests for the title, its rows and its episodes, for the answers that count. Leaving is a later one.
  int _turn = 0, _rowTurn = 0, _seasonTurn = 0;
  Timer? _change, _retry, _retryEpisodes;

  final _stops = Stops<web.HTMLElement>();
  late _HeadedPage _about;
  late _TitleHead _head;
  List<Titles> _rows = [];
  Remote _remote = Remote([1]);
  String? _stop = 'play';

  Page get _page => _about.page;
  BaseItemDto get _item => _details.item;
  BaseItemDto get _version => _details.version;
  Artwork? get _behind => _item.backdrop ?? _item.wide;
  bool get _isSeries => _item.type == BaseItemKind.series;
  bool get _isEpisode => _item.type == BaseItemKind.episode;
  String? get _seriesId => _isSeries ? _item.id : _item.seriesId;
  bool get _canPlay => _item.canPlay && session.profile.canPlayMedia;
  bool get _hasVersions => _item.mediaSources.length > 1;

  /// Has its place for everything until the server has said the rest.
  Page wait() {
    _before = session.played;
    _revision = session.library.revision.value;
    _begin();
    _about.wait(_card);
    return _page;
  }

  void arrive(ItemDetails details) {
    _details = details;
    if (!_page.active) return show();
    _page.isOnWay = false;
    _fillIn();
  }

  void show() {
    if (session.played != _before) {
      _takeUp(session.played);
    } else if (_revision != session.library.revision.value) {
      _apply(session.library.change);
    }
    _begin();
    _fillIn();
  }

  void _begin() {
    final page = app.open('detail', back);
    _about = _HeadedPage(page, session, _behind, stops: _stops)..onMove = _onMove;
    page.leave = _about.dispose;
  }

  void _fillIn() {
    final page = _page;
    _about.light(_behind);
    _drawHead();
    _showRows(_remote);
    final minutes = EveryMinute(session.platform.clock, () => _head.tellTime());
    final stopTime = session.time.today.listen((_) => _timeNote == _findTimeNote() ? null : _redraw());
    _around.open(page, () => _about.cards);
    final stop = session.library.revision.listen((_) {
      if (_apply(session.library.change)) _redraw();
      unawaited(_renew());
    });
    page
      ..resume = show
      ..control = _control
      ..leave = () {
        stop();
        _change?.cancel();
        _retry?.cancel();
        _retryEpisodes?.cancel();
        _turn++;
        _rowTurn++;
        _seasonTurn++;
        minutes.stop();
        stopTime();
        _around.close();
        _about.dispose();
      };
    _bringRows();
    _revision == session.library.revision.value ? _complete() : unawaited(_renew());
  }

  /// What somebody has watched since. The page moves on with it before the server has said so.
  void _takeUp(LastPlayed? last) {
    _before = last;
    if (last == null) return;
    _revision = -1;
    _details = _details.asWatched(last.isOver);
    if (!_isInSeries(last.item) && !_isInSeries(last.upNext) && last.item.id != _item.id) return;
    _last = _unsaid = last;
    if (_isInSeries(last.upNext)) _seasonId = last.upNext?.seasonId ?? _seasonId;
    _stop = _playedOn == null ? 'play' : 'next';
    _places.clear();
    _placeEpisode();
  }

  bool _isInSeries(BaseItemDto? episode) => episode?.seriesId != null && episode?.seriesId == _seriesId;

  /// What comes next has the highlight of the episodes, where it is among them.
  void _placeEpisode() {
    final at = _rows.indexWhere((row) => row.episodes);
    if (at < 0) return;
    if (_last?.placeIn(_rows[at].items) case final place?) _remote.remember(at + 1, place);
  }

  Duration _positionOf(BaseItemDto video) => _unsaid?.upNext?.id == video.id ? _unsaid!.position : video.resumePosition;

  /// What the play button starts, and where the server keeps how far it was watched.
  _GoOn? get _target {
    if (!_canPlay) return null;
    if (_isSeries) {
      final next = _isInSeries(_unsaid?.upNext) ? _unsaid!.upNext : _details.nextUp;
      return next == null ? null : (item: next, position: _positionOf(next));
    }
    return _item.isHolder ? null : (item: _item, position: _positionOf(_version));
  }

  /// Where to go on in the series after playing from the page of one of its episodes.
  _GoOn? get _playedOn {
    final next = _last?.upNext;
    final isOther = _isEpisode && _isInSeries(next) && next?.id != _item.id;
    return isOther ? (item: next!, position: _last!.position) : null;
  }

  /// What comes after an episode that was watched, here or before.
  _GoOn? get _following => switch (_details.following) {
    _ when !_canPlay => null,
    _ when _playedOn != null => _playedOn,
    final next? => (item: next, position: next.resumePosition),
    null => null,
  };

  void _drawHead() {
    _about.clear();
    final source = _details.source;
    _head = _TitleHead(
      _about.copy,
      session,
      _item,
      version: _version,
      badges: source == null
          ? const []
          : describeFile(source, sound: _tracks.findSound(_item, source), is3D: _version.video3DFormat != null),
      mayHaveTagline: _card.mayHaveTagline,
    );
    _about
      ..tell(_head.story, () => app.about(_item, show))
      ..note(_timeNote = _findTimeNote());
    _addButtons();
    if (source != null && _target != null && !_isSeries) _addChoices(source);
    if (_about.buttons.isEmpty) _about.button('replay', t('back'), back);
  }

  /// Why it does not end today, for somebody with a limit. As it stands on the page.
  String? _timeNote;

  String? _findTimeNote() {
    final target = _target ?? (item: _item, position: Duration.zero);
    return describeTimeFor(
      target.item,
      session.time.today.value,
      position: target.position,
      now: session.platform.clock.now(),
    );
  }

  void _addButtons() {
    if (_canRead(session, _item)) {
      _about.button('book', describeReading(_item), () => app.read(session, _item, show));
      if (_item.isStarted) {
        _about.button('replay', t('read_from_start'), () => app.readFromStart(session, _item, show));
      }
    }
    if (_target case (:final item, :final position)?) {
      _about.button('play', _playLabel(item, position), () => _goOn(item, position));
      if (position > Duration.zero) {
        _about.button('replay', t('play_from_start'), () => _play(item, Duration.zero));
      }
    }
    if (_following case (:final item, :final position)?) {
      _about.button('next', _playLabel(item, position), () => _goOn(item, position));
    }
    if (_item.hasTrailer && session.profile.canPlayMedia) _about.button('trailer', t('trailer'), _playTrailers);
    if (_canPlay && _item.isHolder) _about.button('shuffle', t('shuffle'), _shuffle);
    if (_item.canMarkPlayed) _about.watched(_version, _mark);
    if (_item.canFavorite) _about.favorite(_item, _mark);
    if (app.hasItemMenu(session, _version, special: _around.choices)) {
      _about.button(
        'more',
        t('more'),
        () => app.itemMenu(session, _version, show, pageId: _version.id, special: _around.choices),
      );
    }
  }

  String _playLabel(BaseItemDto target, Duration position) {
    final isResuming = position > Duration.zero;
    final episode = target.id == _item.id ? null : describePlaying(target, isResuming: isResuming);
    return episode ?? (isResuming ? t('resume', {'position': formatClock(position)}) : t('play'));
  }

  /// The version and the tracks, where there is something to choose.
  void _addChoices(MediaSourceInfo source) {
    final audio = source.audioStreams, subtitles = source.subtitleStreams;
    void choice<T>(
      String icon,
      String name,
      List<({T value, String name, String? detail})> options,
      T selected,
      void Function(T) choose,
    ) {
      final at = max(0, options.indexWhere((option) => option.value == selected));
      _about.choice(icon, '$name: ${options[at].name}', () {
        _Drawer(_page).ask(
          name,
          [for (final option in options) _option(option.name, () => choose(option.value), detail: option.detail)],
          chosen: {at},
          focus: at,
        );
      });
    }

    List<({int value, String name, String? detail})> list(List<MediaStream> tracks, int? selected) => [
      for (final (:index, :label, :detail) in listTracks(
        tracks,
        languages: trackLanguages(session.profile, session.preferences, tracks, selected: selected),
        isConverted: session.playback.isConverted,
      ))
        (value: index, name: label, detail: detail),
    ];

    if (_hasVersions) {
      choice<String?>(
        'versions',
        t('version'),
        [for (final source in _item.mediaSources) (value: source.id, name: source.name ?? '', detail: null)],
        _version.id,
        _chooseVersion,
      );
    }
    if (audio.length > 1) {
      final heard = _tracks.findHeard(_item, source) ?? audio.first.index!;
      choice('audio', t('audio'), list(audio, heard), heard, (index) => _choose(() => _tracks.chooseAudio(index)));
    }
    if (subtitles.isNotEmpty) {
      final shown = _tracks.findShown(_item, source);
      choice(
        'subtitles',
        t('subtitles'),
        [(value: noSubtitles, name: t('off'), detail: null), ...list(subtitles, shown)],
        shown,
        (index) => _choose(() => _tracks.chooseSubtitle(index)),
      );
    }
  }

  void _choose(Action choose) {
    choose();
    _redraw();
  }

  Future<void> _chooseVersion(String? id) async {
    final page = _page;
    ItemDetails? details;
    final isHere = await _attempt(page, () async => details = await session.details.load(_item, versionId: id));
    if (!isHere || !page.active) return;
    _versionId = id;
    _take(details!);
  }

  /// What the server has just said about the title counts from here on, and not what somebody asked for before.
  void _take(ItemDetails details) {
    _turn++;
    final isSame = _unsaid == null && isSameJson(_say(_details), _say(details));
    _tracks.follow(before: _details.source, after: details.source);
    _details = details;
    _unsaid = null;
    if (!isSame) _redraw();
    unawaited(_loadRows());
  }

  static List<Object?> _say(ItemDetails details) => [
    for (final item in [details.item, details.version, details.nextUp, details.following])
      if (item != null) _visible(item) else null,
  ];

  void _goOn(BaseItemDto target, Duration position) => _play(target, session.player.getResumePoint(target, position));

  /// Another episode is another file.
  void _play(BaseItemDto target, Duration position) => target.isBook
      ? unawaited(app.hear(session, target, show, from: position))
      : app.watch(
          session,
          target,
          _onWatched,
          position: position,
          tracks: target.id == _item.id ? _tracks.choiceOf(_hasVersions ? _version.id : null) : const TrackChoice(),
        );

  void _onWatched() {
    session.watched();
    show();
  }

  void _shuffle() => _playLineup(
    () => Lineups(client: session.client, library: session.library).shuffled(_item),
    (lineup) => app.watchAll(session, lineup, _onWatched, shuffle: true),
  );

  void _playTrailers() => _playLineup(
    () => session.details.getTrailers(_item.id!).then(Lineup.new),
    (lineup) => app.watchAll(session, lineup, show, shuffle: false),
  );

  Future<void> _playLineup(Future<Lineup> Function() find, void Function(Lineup) play) async {
    final page = _page;
    final lineup = await _hold(page, find);
    if (lineup == null || !page.active) return;
    lineup.items.isEmpty ? app.toasts.show(t('nothing_to_play')) : play(lineup);
  }

  void _mark(Future<UserItemDataDto> Function() work) => unawaited(_attempt(_page, work));

  /// What the server has said about a mark is there before the rest has been loaded again. Returns whether that is about
  /// anything here.
  bool _apply(LibraryChange change) {
    var isAny = false;
    List<BaseItemDto>? all(List<BaseItemDto>? items) => items?.map((item) {
      final marked = change.applyTo(item);
      isAny = isAny || !identical(marked, item);
      return marked;
    }).toList();
    final before = _details;
    _details = before.after(change);
    _seasons = all(_seasons);
    _episodes = all(_episodes);
    if (identical(_details, before)) return isAny;
    _unsaid = null;
    return true;
  }

  /// Says everything above the rows anew. The highlight stays where it is.
  void _redraw() {
    _stop = _about.name ?? _stop;
    _carried.take(_page.root);
    _drawHead();
    final cards = _about.cards;
    _rows = cards.rows;
    cards.dispose();
    _showRows(cards.remote);
    _bringRows();
  }

  void _showRows(Remote remote) {
    final isNew = _remote.lengths.length == 1 && _rows.isEmpty;
    final stops = _about.stops;
    _about.show(_rows, remote, name: isNew && stops.find(_stop) == null ? stops.nameAt(_about.first) : _stop);
    _remote = _about.remote;
    _about.cards
      ..onTitle = _open
      ..onHold = _openMenu
      ..draw();
    _page.press = _press;
    _about.settle();
  }

  /// Down from a season leads to its episodes, also when they are not there yet.
  void _press(Key key) {
    if (_highlighted case final season? when key == Key.down && season != _listed) _showSeason(season);
    _about.press(key);
  }

  /// The one that the remote is on. Null above them.
  Titles? get _row => _about.isAbove ? null : _rows[_remote.row - 1];

  void _onMove() {
    _stop = _about.name ?? _stop;
    if (_row?.episodes == true) {
      if (_about.cards.selected.id case final episode?) _places[_listed!] = episode;
    }
    _around.look();
    if (!_about.isAbove || _rows.isEmpty) unawaited(_lookFurther());
    _followSeason();
  }

  // The rows below.

  ({String? id, int place}) get _shownSeason {
    final seasons = _seasons ?? const [];
    final chosen = seasons.indexWhere((season) => season.id == _seasonId);
    if (chosen >= 0) return (id: _seasonId, place: chosen);
    final episode = _isSeries ? _target?.item ?? _details.nextUp ?? _item : _item;
    final place = findSeason(seasons, episode);
    // Of an episode that is not there, the server may not show the season either.
    final isSure = place >= 0 || !episode.isMissing;
    return episode.seasonId != null && isSure
        ? (id: episode.seasonId, place: place)
        : (id: seasons.firstOrNull?.id, place: 0);
  }

  /// Asks for whatever has not come yet.
  void _complete() {
    if (_related?.isComplete != true) {
      unawaited(_loadRows());
    } else if (_seriesId != null && _episodes == null) {
      unawaited(_loadEpisodes());
    }
  }

  Future<void> _loadRows() async {
    _retry?.cancel();
    final turn = ++_rowTurn;
    final related = await session.details.loadRelated(
      _item,
      hasLiveTv: session.profile.policy?.enableLiveTvAccess == true,
      known: _related ?? const RelatedItems(),
      onSeasons: (seasons) {
        if (turn != _rowTurn) return;
        _seasons = seasons;
        unawaited(_loadEpisodes());
      },
    );
    if (turn != _rowTurn) return;
    _related = related;
    _bringRows();
    if (!related.isComplete) _retry = Timer(delay('retryDelay'), () => unawaited(_loadRows()));
  }

  /// Those of the season on show. What is there already stays when they cannot be had again.
  Future<void> _loadEpisodes() async {
    _bringRows();
    _retryEpisodes?.cancel();
    final turn = ++_seasonTurn;
    final season = _listed;
    List<BaseItemDto> episodes = const [];
    Exception? failure;
    if (season != null) {
      try {
        episodes = await session.library.getEpisodes(seriesId: _seriesId!, seasonId: season);
      } on Exception catch (error) {
        failure = error;
      }
    }
    if (turn != _seasonTurn || failure != null && _episodes != null) return;
    _failure = failure;
    if (failure == null) _episodes = episodes;
    _bringRows();
    if (failure is ServerUnreachable) {
      _retryEpisodes = Timer(delay('retryDelay'), () => unawaited(_loadEpisodes()));
    }
  }

  /// Shows the rows that are known. What stands further up comes first, so that nothing is pushed away by it.
  void _bringRows() {
    final season = _shownSeason.id;
    if (season != _listed) {
      _listed = season;
      _episodes = null;
      _failure = null;
    }
    final cards = _about.cards..bring(_newRows());
    _rows = cards.rows;
    if (_related != null) _around.ready();
    _onMove();
  }

  List<Titles> _newRows() {
    final related = _related;
    if (_seriesId != null && _seasons == null) return const [];
    if (related == null && (_item.partCount ?? 1) > 1) return const [];
    final parts = related?.parts ?? const <BaseItemDto>[];
    final (id: _, :place) = _shownSeason;
    final seasons = _seasons ?? const <BaseItemDto>[];
    final chapters = mapChapters(_version);
    final similar = [...?related?.similar.where((item) => app.platform.canOpen(item) || canListen(item))];
    return [
      if (parts.isNotEmpty) Titles(t('parts'), parts, wide: true, caption: (part) => captionPart(part, parts)),
      if (related?.volumes ?? const [] case final volumes when volumes.isNotEmpty)
        Titles(
          _item.wholeName!,
          volumes,
          caption: captionVolume,
          start: max(0, volumes.indexWhere((volume) => volume.id == _item.id)),
        ),
      ?_around.showSeasons(seasons, current: place),
      ?_episodeRow(seasons.elementAtOrNull(max(0, place))?.indexNumber),
      if (_item.castAndCrew case final credits when credits.isNotEmpty)
        Titles.credits(_item.isBook ? t('people') : t('cast_and_crew'), credits),
      if (_item.guestStars case final credits when credits.isNotEmpty) Titles.credits(t('guest_stars'), credits),
      // The server makes these pictures only when it is told to. An audiobook has none, and its chapters matter more.
      if (_canPlay && (chapters.firstOrNull?.picture != null || _item.isBook && chapters.length > 1))
        Titles(
          t('chapters'),
          [for (final (index, chapter) in chapters.indexed) BaseItemDto.of(name: chapter.name, indexNumber: index)],
          wide: chapters.any((chapter) => chapter.picture != null),
          numbered: chapters.every((chapter) => chapter.picture == null),
          start: max(0, chapters.indexAt(_item.resumePosition)),
          caption: (item) => (title: item.name ?? '', detail: formatClock(chapters[item.indexNumber!].start)),
          picture: (item) => chapters[item.indexNumber!].picture,
        ),
      if (related != null) ...[
        if (related.extras.isNotEmpty) Titles(t('extras'), related.extras, wide: true, caption: captionExtra),
        if (related.programs.isNotEmpty) Titles(t('on_tv'), related.programs, wide: true, caption: captionShowing),
        if (related.collections.isNotEmpty) Titles(t('collections'), related.collections),
        if (similar.isNotEmpty) Titles(t('more_like_this'), similar),
      ],
    ];
  }

  /// Empty places hold the row until its episodes are there. In the place of one that did not come is what helps.
  Titles? _episodeRow(int? number) {
    if (_seriesId == null || _listed == null) return null;
    final name = t('episodes');
    if (_episodes case final episodes?) {
      int find(String? id) => episodes.indexWhere((episode) => episode.id == id);
      final current = switch (_places[_listed]) {
        final place? => find(place),
        null => _last?.placeIn(episodes) ?? find(_target?.item.id ?? _item.id),
      };
      return _around.showEpisodes(episodes, number, current: max(0, current));
    }
    _around.showEpisodes(const [], null);
    if (_failure case final failure?) {
      final reason = problem(failure);
      return Titles(
        name,
        [
          BaseItemDto.of(name: t('try_again')),
          if (reason == t('error_unexpected')) BaseItemDto.of(name: t('report_send')),
        ],
        note: reason,
        wide: true,
        strip: true,
        episodes: true,
      );
    }
    return Titles(name, List.filled(size('placeholders'), BaseItemDto.of()), wide: true, waiting: true, episodes: true);
  }

  bool _hasLooked = false;

  /// The title as it was when that could not be had. It is asked for again once the title has come anew.
  BaseItemDto? _missed;

  /// What others have in common with it is only for whoever goes down the page.
  Future<void> _lookFurther() async {
    if (_hasLooked || _related == null || identical(_missed, _item)) return;
    _hasLooked = true;
    final (page, item) = (_page, _item);
    try {
      final shared = await session.library.getShared(item);
      _hasLooked = page.root.isConnected;
      if (!_hasLooked || shared.isEmpty) return;
      _about.cards.append([
        Titles(t('explore'), [for (final group in shared) group.example!], wide: true, shared: shared),
      ]);
    } on Exception catch (_) {
      _hasLooked = false;
      _missed = item;
    }
  }

  /// Waits for the highlight to rest, so passing over a season does not load it.
  void _followSeason() {
    _change?.cancel();
    final season = _highlighted;
    if (season == null) return;
    if (season == _listed) {
      _seasonId = season;
    } else {
      _change = Timer(delay('backdropDelay'), () => _showSeason(season));
    }
  }

  /// The season that the highlight is on. Null for what comes after them.
  String? get _highlighted => _row?.seasons == true ? _seasons?.elementAtOrNull(_remote.column)?.id : null;

  void _showSeason(String season) {
    _seasonId = season;
    unawaited(_loadEpisodes());
  }

  void _open(BaseItemDto entry) {
    final row = _row!;
    if (_around.choose(row, entry)) return;
    if (row.strip) {
      if (_remote.column > 0) return unawaited(app._report(_page));
      _failure = null;
      unawaited(_loadEpisodes());
    } else if (row.shared?[_remote.column] case final shared?) {
      app.libraryPage(session, BaseItemDto.of(name: shared.name), show, query: shared.query);
    } else if (row.picture != null) {
      _play(_item, mapChapters(_version)[_remote.column].start);
    } else if (row.name == t('parts') || row.name == t('extras')) {
      app.playCard(session, entry, show);
    } else if (entry.id != null) {
      // From one episode or volume to the next, Back still leads out of the series in one step.
      final isVolume = row.name == _item.wholeName;
      if (isVolume && entry.id == _item.id) return;
      app.title(session, entry, row.episodes && _isEpisode || isVolume ? back : show);
    }
  }

  void _openMenu(BaseItemDto entry) {
    final row = _row!;
    if (_around.choose(row, entry) || row.strip || row.shared != null || entry.id == null) return;
    app.itemMenu(session, entry, show, pageId: row.episodes ? _item.id : null);
  }

  void _control(ControlRequest request) {
    if (!request.isPlay) return;
    if (_about.isAbove) {
      if (_playedOn ?? _target case (:final item, :final position)?) _goOn(item, position);
      return;
    }
    final row = _row!;
    if (!row.strip && row.picture == null && row.shared == null) app.playCard(session, _about.cards.selected, show);
  }

  /// What somebody did elsewhere, or the server has learnt. The page stays as it is until that has come.
  Future<void> _renew() async {
    final turn = ++_turn;
    final revision = session.library.revision.value;
    try {
      final details = await session.details.load(_item, versionId: _versionId);
      if (turn != _turn) return;
      _revision = revision;
      _take(details);
    } on Exception catch (error) {
      session.platform.log.debug('Could not renew the page of a title: $error');
      if (turn == _turn) _complete();
    }
  }
}
