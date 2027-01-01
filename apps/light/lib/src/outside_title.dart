part of 'pages.dart';

extension OutsidePages on App {
  /// The page of whatever is not in our library. Makes way for our own page when it is there after all.
  void outside(Session session, BaseItemDto item, Action back) {
    switch (item.type) {
      case BaseItemKind.genre || BaseItemKind.studio:
        outsideSubject(session, item, back);
      case BaseItemKind.person:
        personPage(session, item, back);
      case _:
        loadOutside(() => session.outside.requests.getFacts(item), (facts) {
          if (facts.title.inLibrary case final ours?) return title(session, ours, back);
          _OutsideTitle(this, session, item, back, facts).show();
        }, back);
    }
  }
}

class _OutsideTitle {
  _OutsideTitle(this.app, this.session, this.item, this.back, this._facts);

  final App app;
  final Session session;
  final BaseItemDto item;
  final Action back;
  OutsideFacts _facts;
  Requests get _requests => session.outside.requests;
  OutsideTitle get _title => _facts.title;
  DateTime get _now => session.platform.clock.now();

  List<BaseItemDto>? _missing;
  bool _isOver = false;

  late final _Stand _stand = _Stand(app, session, back, style: 'standing')
    ..onTitle = _open
    ..onHold = _openMenu
    ..onStory = (() => app.about(_title.item, show))
    ..onMove = () {
      if (_missing == null && (_stand.remote.row > 0 || _stand.rows.isEmpty)) unawaited(_look());
    };
  Page get _page => _stand.page;

  void show() {
    final page = _stand.open(_title.item.backdrop ?? _title.item.wide)..resume = show;
    _isOver = false;
    final visit = OutsideVisit(
      item,
      requests: _requests,
      connection: session.outside.seerr,
      onArrival: (_) {},
      shown: _facts,
    );
    final turns = _WhileSeen(page, every: () => visit.pace, onTurn: visit.keepUp);
    final seconds = _WhileSeen(
      page,
      every: () => const Duration(seconds: 1),
      onTurn: () {
        if (_countsDown) _tell();
        if (_title.coming != null) _stand.refresh();
      },
    );

    Future<void> refresh() async {
      try {
        _facts = await visit.load();
      } on Exception {
        // It asks again by itself.
        return;
      }
      if (_isOver) return;
      turns.begin();
      _drawSoon();
    }

    final reload = visit.reload.listen((_) => unawaited(refresh()));
    final cards = _requests.revision.listen((_) => _stand.refresh());
    page.leave = () {
      _isOver = true;
      turns.stop();
      seconds.stop();
      reload();
      cards();
      visit.close();
      _stand.dispose();
    };
    page.control = _onPlay;
    _draw();
  }

  void _draw() {
    _tell();
    _stand.draw(_title.item, _actions, _arrange());
  }

  /// Whatever is over the page keeps it as it is.
  void _drawSoon() {
    if (_isOver) return;
    if (_page.active) {
      _page.whenBrowsing = null;
      return _draw();
    }
    _page.whenBrowsing = _drawSoon;
  }

  /// Our own server has to look for each of those titles, which is a lot to ask for everyone who only reads the page.
  Future<void> _look() async {
    _missing = const [];
    try {
      _missing = await _requests.getMissingAround(_title.item);
    } on Exception {
      return;
    }
    if (_missing!.isNotEmpty) _drawSoon();
  }

  /// What the line is about: the ordinary version, or else the one in 4K.
  Download? get _download => _title.inLibrary == null
      ? [
          for (final Report(:standing, :download) in [_title.normal, _title.in4k])
            if (standing == Standing.loading) download,
        ].firstOrNull
      : null;

  bool get _countsDown =>
      _download?.firstArrival != null || _title.normal.endedAt != null || _title.in4k.endedAt != null;

  String? _told;

  /// How it stands in a sentence or two, with a line for a download.
  void _tell() {
    final text = describeStanding(
      _title,
      me: _facts.me,
      allowance: _facts.allowance,
      canAsk: _requests.canAsk(_title.item),
      today: _now,
    );
    final progress = _download?.progress;
    final told = '$text $progress';
    final note = _stand.note;
    if (_told == told && note.childElementCount > 0) return;
    _told = told;
    note.textContent = '';
    add(note, progress == null ? 'standing-text type-body' : 'standing-text type-tight', text);
    if (progress != null) add(add(note, 'standing-line'), 'done').style.width = '${progress * 100}%';
  }

  /// There always is one, so that the highlight has a place.
  List<_StandAction> get _actions {
    final asking = _Asking(_page, _facts);
    final ours = _title.inLibrary;
    final offers = asking.offers.ofTitle;
    return [
      if (ours != null) (icon: 'movie', label: t('open'), isMain: true, choose: () => app.title(session, ours, back)),
      for (final offer in offers)
        (icon: _offerIcon(offer.kind), label: offer.label, isMain: offer.isMain, choose: () => asking.take(offer)),
      if (ours == null && offers.isEmpty)
        hasAbout(_title.item)
            ? (icon: 'info', label: t('about_more'), isMain: true, choose: () => app.about(_title.item, show))
            : (icon: 'back', label: t('back'), isMain: true, choose: back),
    ];
  }

  List<Titles> _arrange() {
    final credits = _title.item.castAndCrew.where((credit) => credit.person.id != null).toList();
    return [
      if (_title.inLibrary == null) ..._comingRows(session, _title.coming),
      if (_title.seasons.isNotEmpty)
        Titles(
          t('seasons'),
          [for (final season in _title.seasons) BaseItemDto.of(name: nameSeason(season))],
          strip: true,
          icons: [
            for (final season in _title.seasons)
              switch (signFor(
                _title.normal.seasons[season.indexNumber] ?? Standing.free,
                isKept: _title.isSeasonKept(season.indexNumber, is4k: false),
              )) {
                final sign? => signIcon(sign),
                null => null,
              },
          ],
        ),
      if (credits.isNotEmpty) Titles(t('cast_and_crew'), [for (final credit in credits) credit.item], credits: credits),
      if (_missing case final missing? when missing.isNotEmpty)
        Titles(t('not_in_library'), missing, dress: dresser(session.outside)),
    ];
  }

  void _open(BaseItemDto entry) {
    final row = _stand.rows[_stand.remote.row - 1];
    if (row.strip) {
      unawaited(_Asking(_page, _facts).ask(ticked: [_title.seasons[_stand.remote.column].indexNumber!]));
    } else if (row.coming) {
      _tellComing(app, entry, _title.coming);
    } else {
      app.title(session, entry, show);
    }
  }

  void _openMenu(BaseItemDto entry) {
    final row = _stand.rows[_stand.remote.row - 1];
    row.strip || row.coming || row.credits != null ? _open(entry) : app.itemMenu(session, entry, show);
  }

  /// The title itself, once it is there. On a card what that is about.
  void _onPlay(ControlRequest request) {
    if (request.isPlay) {
      final row = _stand.remote.row;
      if (row == 0) {
        if (_title.inLibrary case final ours?) app.playCard(session, ours, show);
      } else if (_stand.rows[row - 1].dress != null && !_stand.rows[row - 1].coming) {
        app.playCard(session, _stand.selected, show);
      }
    }
  }
}

/// The episodes that are on their way, in a row for each season but [except].
List<Titles> _comingRows(Session session, Download? download, {Set<int?> except = const {}}) {
  final seasons = {for (final episode in download?.episodes ?? const <EpisodeRef>[]) episode.season};
  return [
    for (final season in seasons.difference(except)) _comingRow(session, download!.ofSeasons([season])!, season),
  ];
}

Titles _comingRow(Session session, Download download, int season) {
  final row = t('coming_season', {
    'season': describeSeasons([season]),
  });
  Dress dress(BaseItemDto item) {
    final own = download.ofEpisode(season, item.indexNumber!)!;
    return (
      caption: (title: item.name!, detail: describeComing(own, now: session.platform.clock.now()).join(' · ')),
      sign: null,
      progress: own.progress,
      number: item.indexNumber,
    );
  }

  return Titles(
    row,
    note: download.isCut ? t('coming_more') : null,
    [
      for (final episode in download.episodes)
        BaseItemDto.of(
          type: BaseItemKind.episode,
          name: [
            t('episode_named', {'number': episode.number}),
            ?episode.name,
          ].join(' · '),
          indexNumber: episode.number,
          parentIndexNumber: season,
        ),
    ],
    wide: true,
    coming: true,
    dress: dress,
  );
}

/// Says what there is to know about an episode that is not here yet, instead of a page that our server does not have.
void _tellComing(App app, BaseItemDto episode, Download? download) {
  final own = download?.ofEpisode(episode.parentIndexNumber, episode.indexNumber);
  if (own == null) return;
  app.toasts.show(
    describeDownload(own, now: app.platform.clock.now()),
    title: [
      describeSeasons([own.episodes.single.season]),
      t('episode_named', {'number': own.episodes.single.number}),
    ].join(' · '),
    subject: 'coming',
  );
}
