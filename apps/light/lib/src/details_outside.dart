part of 'pages.dart';

/// What the page of a film, series, season or collection of ours says of what is not here: more of it that this person can
/// ask for, the episodes that are on their way, and other titles around it. Nobody waits for any of that.
class _DetailOutside {
  _DetailOutside(this._app, this._session, this._item);

  final App _app;
  final Session _session;
  final BaseItemDto _item;
  Requests get _requests => _session.outside.requests;
  bool get _isOn => _session.outside.isOn;
  bool get _isSeason => _item.type == BaseItemKind.season;

  Page? _page;
  late bool Function() _isDown;
  late Action _onChange, _onRefresh;
  Action? _stopState;
  List<Action> _stops = const [];

  /// Whether everything else on the page is there.
  bool _isReady = false;
  bool _isAsking = false;

  /// The latest one, for the answer that counts.
  int _question = 0;

  /// What had been done about requests when it asked.
  int? _acts;
  OutsideFacts? _facts;
  Download? _coming;
  List<BaseItemDto>? _missing;

  /// The seasons and the episodes of ours that are on show.
  List<BaseItemDto> _seasons = const [], _episodes = const [];
  int? _season;

  /// The season on show among those, and the episode to watch.
  int? _current;
  String? _next;

  /// Follows it for as long as [page] is there. [cards] has its rows.
  void open(Page page, Cards Function() cards) => follow(
    page,
    isDown: () => cards().remote.row != 0 || cards().rows.isEmpty,
    onChange: () => arrange(cards()),
    onRefresh: () => cards().refresh(),
  );

  /// The same for a page that shows it in a way of its own. [isDown] says whether somebody has gone down there, or cannot.
  /// [onChange] hears when there is something else to show, and [onRefresh] when there may be something else to say of it.
  void follow(Page page, {required bool Function() isDown, required Action onChange, required Action onRefresh}) {
    _page = page;
    _isDown = isDown;
    _onChange = onChange;
    _onRefresh = onRefresh;
    // It can come later than the page, and be taken away while that is open.
    _stopState = _session.outside.seerr.state.listen((_) {
      _begin();
      if (_isReady) ready();
    });
    _begin();
  }

  void _begin() {
    _end();
    if (!_isOn) return _forget();
    final turns = _WhileSeen(
      _page!,
      every: () => titleRefresh,
      onTurn: () => _coming != null && !_isAsking ? unawaited(_ask()) : null,
    );
    final minutes = Timer.periodic(const Duration(minutes: 1), (_) => _onRefresh());
    _stops = [
      turns.stop,
      minutes.cancel,
      _requests.revision.listen((_) => _onRefresh()),
      _requests.acts.listen((_) => _isReady ? unawaited(_ask()) : null),
    ];
  }

  void _end() {
    for (final stop in _stops) {
      stop();
    }
    _stops = const [];
  }

  void _forget() {
    _question++;
    _acts = _facts = _coming = _missing = column = null;
  }

  void close() {
    _stopState?.call();
    _end();
  }

  /// Everything else on the page is there. Also for whoever comes back, when an answer can have come meanwhile.
  void ready() {
    _isReady = true;
    if (_isOn && _acts != _requests.acts.value) unawaited(_ask());
    look();
    _tell();
  }

  Future<void> _ask() async {
    if (const {BaseItemKind.boxSet, BaseItemKind.person}.contains(_item.type)) return;
    final question = ++_question;
    _isAsking = true;
    _acts = _requests.acts.value;
    OutsideFacts? facts;
    Download? coming;
    try {
      if (_isSeason) {
        coming = _item.seriesId == null ? null : await _requests.getComing(_item.seriesId!);
      } else {
        facts = await _requests.getOwnFacts(_item);
        coming = facts?.title.coming;
      }
    } on Exception {
      // The page does without it.
      return;
    } finally {
      if (question == _question) _isAsking = false;
    }
    if (question != _question) return;
    _facts = facts;
    _coming = coming;
    _tell();
  }

  /// Our own server has to look for each of those titles, which is a lot to ask for everyone who only presses Play. So it
  /// waits until somebody goes down, where there is anything to go down to.
  void look() {
    if (!_isOn || !_isReady || _isSeason || _missing != null || !_isDown()) return;
    final none = _missing = <BaseItemDto>[];
    unawaited(
      _requests
          .getMissingAround(_item)
          .then((missing) {
            // It was taken away meanwhile.
            if (!identical(_missing, none)) return;
            _missing = missing;
            if (missing.isNotEmpty) _tell();
          })
          .onError<Exception>((_, _) {}),
    );
  }

  /// Whatever is over the page keeps it as it is.
  void _tell() {
    final page = _page;
    if (page == null || !page.root.isConnected) return;
    if (page.active) return _onChange();
    page.whenBrowsing ??= () {
      page.whenBrowsing = null;
      _tell();
    };
  }

  /// What the library lacks around it. Null without any, or as long as nobody has looked.
  Titles? get missingRow => switch (_missing) {
    final missing? when _isOn && missing.isNotEmpty => Titles(
      t('not_in_library'),
      missing,
      dress: dresser(_session.outside),
    ),
    _ => null,
  };

  /// The highlight among those, where they are below a grid and not in a row of the page.
  int? column;

  /// The row of [seasons] of ours, where the one at [current] is on show. Null without any, unless more can be had.
  Titles? showSeasons(List<BaseItemDto> seasons, {required int current}) {
    _seasons = seasons;
    _current = current;
    return _seasonRow;
  }

  /// The row for [episodes] of ours, with those that are on their way where they belong. Null without any.
  Titles? showEpisodes(List<BaseItemDto> episodes, int? season, {int current = 0}) {
    _episodes = episodes;
    _season = season;
    _next = current < episodes.length ? episodes[current].id : null;
    return _episodeRow();
  }

  /// [episodes] of ours with those that are on their way where they belong.
  List<BaseItemDto> withThoseComing(List<BaseItemDto> episodes, int? season) =>
      withComing(episodes, _coming, season: season);

  Download? comingOf(BaseItemDto episode) => _coming?.ofEpisode(episode.parentIndexNumber, episode.indexNumber);

  void tellComing(BaseItemDto episode) => _tellComing(_app, episode, _coming);

  Titles? _episodeRow() {
    final all = withThoseComing(_episodes, _season);
    if (all.isEmpty) return null;
    return Titles(
      t('episodes'),
      all,
      wide: true,
      episodes: true,
      dress: _dress,
      start: max(0, all.indexWhere((episode) => episode.id == _next)),
    );
  }

  Dress? _dress(BaseItemDto episode) {
    if (!episode.isComing) return null;
    final own = comingOf(episode);
    return (
      caption: captionEpisode(episode, _session.platform.clock.now(), coming: own),
      sign: own == null ? null : TitleSign.onItsWay,
      progress: own?.progress,
      number: null,
    );
  }

  _Asking? get _asking => switch ((_page, _facts)) {
    (final page?, final facts?) when _isOn => _Asking(page, facts),
    _ => null,
  };

  /// What is left to do about it, for the menu of the page.
  List<MenuChoice> get choices => switch (_asking) {
    final asking? => asking.choicesOf(asking.offers.ofOwnPage),
    null => const [],
  };

  (RequestOffer, Standing?)? get _more => _item.type == BaseItemKind.series ? _asking?.offers.moreSeasons : null;

  /// The seasons with a button at the end for those that are not here. Null without either.
  Titles? get _seasonRow {
    final more = _more;
    if (_seasons.isEmpty && more == null) return null;
    final sign = switch (more) {
      (_, final standing?) => switch (signFor(standing)) {
        final sign? => signIcon(sign),
        null => 'error',
      },
      _ => 'add',
    };
    return Titles(
      '',
      [..._seasons, if (more != null) BaseItemDto.of(name: more.$1.label)],
      seasons: true,
      current: _current,
      start: _current == null ? 0 : max(0, _current!),
      icons: [for (final season in _seasons) season.isPlayed ? 'check' : null, if (more != null) sign],
    );
  }

  /// OK on [entry] of the [row], or holding it. Returns false for what is ours.
  bool choose(Titles row, BaseItemDto entry) {
    if (row.seasons && entry.id == null) {
      if (_more case (final offer, _)?) _asking!.take(offer);
      return true;
    }
    if (!row.coming && !entry.isComing) return false;
    tellComing(entry);
    return true;
  }

  /// Puts what is new into the rows of [cards]. The highlight stays where it is.
  void arrange(Cards cards) {
    void put(int at, Titles? row, {required int before}) {
      if (row == null) return at < 0 ? null : cards.removeAt(at);
      if (at < 0) return cards.insert(before, row);
      if (row.coming || !cards.rows[at].isLike(row)) cards.replace(at, row);
    }

    int place(bool Function(Titles row) isIt) => cards.rows.indexWhere(isIt);
    if (_item.type == BaseItemKind.series || _seasons.isNotEmpty)
      put(place((row) => row.seasons), _seasonRow, before: 0);
    final seasons = place((row) => row.seasons);
    if (_season != null) put(place((row) => row.episodes), _episodeRow(), before: seasons + 1);

    final above = max(seasons, place((row) => row.episodes)) + 1;
    final coming = _isSeason
        ? const <Titles>[]
        : _comingRows(_session, _coming, except: {for (final season in _seasons) season.indexNumber});
    final names = {for (final row in coming) row.name};
    for (var at = cards.rows.length - 1; at >= 0; at--) {
      if (cards.rows[at].coming && !names.contains(cards.rows[at].name)) cards.removeAt(at);
    }
    for (final (index, row) in coming.indexed) {
      put(place((other) => other.coming && other.name == row.name), row, before: above + index);
    }

    final shared = place((row) => row.shared != null);
    put(place((row) => row.name == t('not_in_library')), missingRow, before: shared < 0 ? cards.rows.length : shared);
    cards.refresh();
  }
}
