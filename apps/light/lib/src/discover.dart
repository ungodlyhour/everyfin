part of 'pages.dart';

extension DiscoverPlace on App {
  /// Has a place for it beside Home for as long as the server offers it, and nothing at all otherwise.
  void offerDiscover(Session session, Places places) {
    followOutside(session);
    if (session.outside.hasPlace) places.rearrange();
    _hearArrivals(session);
  }

  /// The six places say nothing of it. There it begins with everything else, which has pages that do.
  void followOutside(Session session) {
    final outside = session.outside;
    outside.start(() {
      if (session != this.session) return;
      _hearArrivals(session);
      places?.rearrange();
      if (!outside.isOn) _closeOutside(outside);
    });
  }

  void _hearArrivals(Session session) {
    if (session.outside.hasPlace && !session.usesSimpleHome) arrivals ??= _Arrivals(this, session);
  }

  void _stopArrivals() {
    arrivals?.close();
    arrivals = null;
  }

  void _closeLost() {
    if (session?.outside case final outside? when !outside.isOn) _closeOutside(outside);
  }

  /// What is open of it goes with it, and so do the menus and questions about it on pages of ours. As long as there is a
  /// place for Discover, that says what is wrong.
  void _closeOutside(Outside outside) {
    while (current?.root.matches('.of-requests') ?? false) {
      current!.back();
    }
    final root = current?.root;
    if (root?.closest('.outside') == null) return;
    if (outside.hasPlace && root!.matches('.home, .failure')) return;
    final places = this.places;
    places == null ? startAgain() : places.returnHome();
  }

  void discover(Session session, Action back) => _Discover(this, session, back).start();

  /// Everything else is the nearest to it that there is beside the six places.
  void openDiscover(Session session) {
    if (places case final places?) return places.go(Places.discover);
    everything(session, startAgain);
  }
}

/// What there is beyond the library: what waits for approval, what someone asked for, and the rows that whoever runs the
/// server set up.
class _Discover {
  _Discover(this.app, this.session, this.back);

  final App app;
  final Session session;
  final Action back;
  Outside get outside => session.outside;
  Discover get _discover => outside.discover;

  List<Titles> _rows = [];

  /// What the rows were made from.
  List<List<BaseItemDto>?> _made = [];
  Remote _remote = Remote([1]);

  /// The title that the page is about, also while the highlight is among names to choose from.
  BaseItemDto? _title;

  /// How often there had been another account when the rows came.
  int? _moves;

  void start() => app.loadOutside(_discover.load, (_) {
    _moves = outside.seerr.moves.value;
    show();
  }, back);

  /// Those that come and go with what is new are above it. This leads to the lists at any time.
  Titles get _lists {
    final filters = _filters;
    return Titles(filters.length == 1 ? t('your_requests') : t('requests'), [
      for (final filter in filters) BaseItemDto.of(name: filters.length == 1 ? t('show_all') : describeFilter(filter)),
    ], strip: true);
  }

  List<RequestFilter> get _filters => RequestFilter.of(outside.seerr.person);

  bool get _isEmpty => (_discover.shelves.visible.value?.isEmpty ?? false) && _discover.shelves.failure == null;

  void _arrange() {
    final (before, remote) = (_rows, _remote);
    final shelves = _discover.shelves.visible.value ?? const <Shelf>[];
    _made = [for (final shelf in shelves) shelf.items.value];
    _rows = [for (final shelf in shelves) _outsideTitles(session, shelf), _lists];
    _remote = Remote([1, for (final row in _rows) row.items.length], row: 1);
    if (before.isEmpty) return;
    for (final (index, row) in _rows.indexed) {
      final old = before.indexWhere((earlier) => earlier.id == row.id);
      if (old < 0) continue;
      final column = remote.at(old + 1);
      final id = before[old].items[column].id;
      final same = id == null ? -1 : row.items.indexWhere((item) => item.id == id);
      _remote.remember(index + 1, same < 0 ? column : same);
    }
    final at = _rows.indexWhere((row) => row.id == before[remote.row - 1].id);
    _remote.row = at < 0 ? remote.row.clamp(1, _rows.length) : at + 1;
  }

  void show() {
    if (!outside.isOn || _moves != outside.seerr.moves.value) return start();
    _arrange();
    final page = app.open('home outside', back);
    final spotlight = _Spotlight(page, session, summaryOf: (item) => describeSuggestion(outside.mixed.reasonOf(item)));
    late Cards cards;
    void tellEmpty() => page.root.classList.toggle('bare', _isEmpty);

    void draw() {
      cards = Cards(page, session, _remote, _rows, [], bind: false)
        ..onHighlight = (item) {
          spotlight.follow(_title = item);
        }
        ..onTitle = _choose
        ..onHold = (item) {
          if (item.id != null && !_rows[_remote.row - 1].strip) app.itemMenu(session, item, show);
        }
        ..onNear = (row) => unawaited(row.shelf?.ensure());
      page.press = cards.press;
      page.hold = () => cards.onHold!(cards.selected);
      cards.draw();
      add(cards.track, 'nothing-here type-heading', t('discover_empty'));
      tellEmpty();
    }

    void update() {
      if (!page.active) {
        page.whenBrowsing = update;
        return;
      }
      page.whenBrowsing = null;
      final shelves = _discover.shelves.visible.value ?? const <Shelf>[];
      final isSame =
          shelves.length == _rows.length - 1 &&
          shelves.indexed.every((at) => at.$2 == _rows[at.$1].shelf) &&
          _rows.last.items.length == _filters.length;
      if (!isSame) {
        cards.dispose();
        _arrange();
        return draw();
      }
      for (final (index, shelf) in shelves.indexed) {
        if (_made[index] == shelf.items.value && shelf.failure.value == null) continue;
        _made[index] = shelf.items.value;
        cards.replace(index, _outsideTitles(session, shelf));
      }
      cards.refresh();
      tellEmpty();
    }

    Timer? calm;
    void later() {
      calm?.cancel();
      calm = Timer(delay('restDelay'), update);
    }

    void again() {
      if (!page.root.isConnected) return;
      app.places?.preview = page.bar?.focused ?? false;
      start();
    }

    void watch() => outside.requests.own.watch(this, visible: page.isSeen);
    final stops = [
      _discover.shelves.revision.listen((_) => later()),
      outside.requests.revision.listen((_) => later()),
      outside.seerr.rights.listen((_) => later()),
      // It has other rows then, and requests of somebody else.
      outside.seerr.moves.listen((_) => again()),
      outside.seerr.state.listen((_) => outside.hasPlace ? again() : null),
    ];
    final minutes = Timer.periodic(const Duration(minutes: 1), (_) => cards.refresh());
    final visits = _WhileSeen(
      page,
      every: () => waitingLife,
      onTurn: _discover.revisit,
      onSight: () {
        watch();
        if (page.isSeen) _discover.revisit();
      },
    );
    page.leave = () {
      outside.requests.own.watch(this, visible: false);
      calm?.cancel();
      minutes.cancel();
      visits.stop();
      for (final stop in stops) {
        stop();
      }
      cards.dispose();
      spotlight.dispose();
    };
    page.control = (request) {
      if (request case ControlPress(
        button: ControlButton.play || ControlButton.playPause,
      ) when page.bar?.focused == false && cards.selected.id != null && !_rows[_remote.row - 1].strip) {
        app.playCard(session, cards.selected, show);
      }
    };
    watch();
    if (_title case final title? when _rows[_remote.row - 1].strip) spotlight.follow(title);
    draw();
    _discover.revisit();
  }

  void _choose(BaseItemDto item) {
    final row = _rows[_remote.row - 1];
    final shelf = row.shelf;
    if (shelf == null) return app.requestLists(session, _filters[_remote.column], show);
    if (row.waiting) {
      unawaited(shelf.retry());
      return;
    }
    if (row.strip) return app.outsideSubject(session, item, show);
    if (item.id == null) return app.showAllOutside(session, row, show);
    if (shelf.kind == ShelfKind.waitingRequests) {
      if (_discover.waitingFor(item) case final entry?) return _openRequest(app.current!, item, entry, show);
    }
    app.title(session, item, show);
  }
}
