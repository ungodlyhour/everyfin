part of 'pages.dart';

extension CollectionPage on App {
  void collection(Session session, BaseItemDto card, Action back) {
    final place = _CollectionPlace(this, session, back);
    load(
      () => _Latest.load(session, () => place.find(card.id!)),
      place.arrive,
      back,
      meanwhile: () => place.wait(card),
    );
  }

  void playList(
    Session session,
    BaseItemDto item,
    Action back, {
    bool shuffle = false,
    int index = 0,
    BaseItemDto? entry,
  }) {
    if (shuffle && item.type == BaseItemKind.playlist && item.isHeard) {
      if (!session.profile.canPlayMedia) return;
      final strip = music ??= MusicStrip(this, session);
      unawaited(strip.shuffle(item));
      return;
    }
    final lineups = Lineups(client: session.client, library: session.library);
    load(
      () => shuffle
          ? lineups.shuffled(item)
          : entry == null
          ? lineups.of(item)
          : lineups.inPlaylist(item.id!, index: index, entry: entry),
      (lineup) {
        if (lineup.items.isEmpty) _news.add(t('nothing_to_play'));
        if (lineup.items.isEmpty || !session.profile.canPlayMedia) return back();
        final items = lineup.items;
        if (items[lineup.start].isSong) {
          back();
          final strip = music ??= MusicStrip(this, session);
          unawaited(session.listening.playAll(items, start: lineup.start));
          return strip.open();
        }
        watchAll(session, lineup, () {
          session.watched();
          back();
        }, shuffle: shuffle);
      },
      back,
      describe: _explain,
    );
  }
}

typedef _Collected = ({BaseItemDto item, CollectionContents contents});

/// A collection with what is in it, in the order its maker chose: CollectionScreen in the client. All of one kind is a
/// grid, and of several kinds each has a row.
class _CollectionPlace {
  _CollectionPlace(this.app, this.session, this.back);

  final App app;
  final Session session;
  final Action back;
  late _Latest<_Collected> _latest;
  late final _around = _DetailOutside(app, session, _item);
  final _stops = Stops<web.HTMLElement>();
  late _HeadedPage _about;

  /// Where the remote is, and above the rows on what.
  Remote _remote = Remote([1]);
  List<Titles> _rows = const [];
  String? _stop;
  LibraryGrid? _grid;

  /// The title the remote is on, to stay on when a grid becomes rows or those a grid. Null above all of them.
  String? _lit;

  /// Goes on with the list that the grid is of by now.
  Action? _relist;

  BaseItemDto get _item => _latest.found.item;
  CollectionContents get _contents => _latest.found.contents;
  Page get _page => _about.page;
  bool get _canPlay => !_contents.isEmpty && session.profile.canPlayMedia;

  Future<_Collected> find(String id) async {
    final (item, contents) = await _both(session.library.getItem(id), session.collections.getContents(id));
    if (contents.list case final list?) await _loadAround(list, () => _grid?.index ?? 0);
    return (item: item, contents: contents);
  }

  Page wait(BaseItemDto card) {
    _begin(card.backdrop);
    _about.wait(card);
    return _page;
  }

  void arrive(_Latest<_Collected> latest) {
    _latest = latest;
    if (!_page.active) return show();
    _page.isOnWay = false;
    _fillIn();
  }

  void show() {
    _latest.resume(_mark);
    _begin(_behind);
    _fillIn();
  }

  void _begin(Artwork? behind) {
    final page = app.open('detail', back);
    _about = _HeadedPage(page, session, behind, stops: _stops);
    page.leave = _about.dispose;
  }

  /// Nothing shows here what the server says of an entry, but its card.
  static _Collected _mark(_Collected found, LibraryChange change) => (
    item: change.applyTo(found.item),
    contents: CollectionContents(
      list: found.contents.list,
      groups: [
        for (final group in found.contents.groups)
          CollectionGroup(kind: group.kind, items: [...group.items.map(change.applyTo)]),
      ],
    ),
  );

  List<Object?> _say(_Collected found) => [
    _visible(found.item),
    for (final group in found.contents.groups) group.items.map(_visible).toList(),
    if (found.contents.list case final list?) _visibleIn(list, _grid?.index ?? 0),
  ];

  Artwork? get _behind {
    final first = _contents.list?[0] ?? _contents.groups.firstOrNull?.items.firstOrNull;
    return _item.backdrop ?? first?.backdrop;
  }

  void _fillIn() {
    final list = _contents.list;
    _about
      ..light(_behind)
      ..clear();
    _drawHead();
    _stop ??= _about.stops.nameAt(_about.first);
    _relist = null;
    list == null || _contents.isEmpty ? _showRows() : _showGrid(list);
    final (stop, leave) = (_latest.follow(_page, mark: _mark, say: _say, show: show, onSame: _relist), _page.leave);
    _page
      ..resume = show
      ..leave = () {
        stop();
        leave();
      };
  }

  void _drawHead() {
    _about.tell(_TitleHead(_about.copy, session, _item).story, () => app.about(_item, show));
    if (_canPlay) {
      _about.button('play', t('play'), _play);
      _about.button('shuffle', t('shuffle'), () => app.playList(session, _item, show, shuffle: true));
    }
    if (!_contents.isEmpty && _item.canMarkPlayed) _about.watched(_item, _change);
    _about.favorite(_item, _change);
    if (app.hasItemMenu(session, _item)) {
      _about.button('more', t('more'), () => app.itemMenu(session, _item, show, pageId: _item.id));
    }
  }

  void _play() => app.playList(session, _item, show);

  void _change(Future<void> Function() work) => unawaited(_attempt(_page, work));

  void _openMenu(BaseItemDto entry) => app.itemMenu(
    session,
    entry,
    show,
    special: [
      if (!entry.isOutside && session.profile.canManageCollections)
        (icon: 'close', label: t('remove_from_collection'), choose: () => _remove(entry)),
    ],
  );

  void _remove(BaseItemDto entry) => _change(() => session.collections.remove(_item.id!, [entry.id!]));

  static Titles _titles(String name, List<BaseItemDto> items, BaseItemKind? kind) => Titles(
    name,
    items,
    square: kind == BaseItemKind.musicAlbum,
    wide: const {BaseItemKind.episode, BaseItemKind.video, BaseItemKind.musicVideo}.contains(kind),
  );

  void _showRows() {
    final rows = [
      for (final group in _contents.groups)
        _titles(group.kind == null ? t('other') : describeKind(group.kind!), group.items, group.kind),
      ?_around.missingRow,
    ];
    final remote = _remote = _keepPlaces(_remote, _rows, rows, buttons: 1);
    _rows = rows;
    if (_grid != null) {
      _grid = null;
      for (final (i, row) in rows.indexed) {
        final column = row.items.indexWhere((item) => item.id == _lit);
        if (_lit == null || column < 0) continue;
        remote
          ..row = i + 1
          ..remember(i + 1, column);
      }
    }
    final cards = _about.show(rows, remote, name: _stop, above: _contents.isEmpty ? size('emptyCollection') : 0);
    if (_contents.isEmpty) {
      final words = session.profile.canManageCollections ? t('collection_empty') : t('nothing_in_it');
      add(cards.track, 'row-title type-heading', words);
    }
    cards
      ..onTitle = ((entry) => app.title(session, entry, show))
      ..onHold = _openMenu
      ..draw();
    _around
      ..open(_page, () => cards)
      ..ready();
    _about.onMove = () {
      _stop = _about.name ?? _stop;
      _around.look();
    };
    _page
      ..control = (request) {
        if (!request.isPlay) return;
        if (!_about.isAbove) return app.playCard(session, cards.selected, show);
        if (_canPlay) _play();
      }
      ..leave = () {
        _around.close();
        _about.dispose();
      };
    _about.settle();
  }

  void _showGrid(PagedList<BaseItemDto> list) {
    final page = _page;
    final stops = _about.stops;
    final track = add(add(page.root, 'viewport'), 'track collection');
    _about.standOn(track);
    _about.hero.style.top = '-${_about.height}px';
    final format = _titles('', [], list[0]?.type);
    final space = widthOf('canvas') - 2 * size('gutter') + size('cardGap');
    final height = format.height + size('labelHeight') + size('gridGap');
    final before = _grid;
    final grid = _grid = LibraryGrid(columns: space ~/ (format.width + size('cardGap')))..part = GridPart.tools;
    if (before != null) {
      grid.follow(before);
    } else if (_remote.row > 0) {
      final lit = _rows[_remote.row - 1].items[_remote.column].id;
      grid
        ..part = GridPart.covers
        ..index = list.find((item) => item.id == lit, near: _remote.column) ?? 0;
      _remote = Remote([1]);
      _rows = const [];
    }
    grid
      ..total = list.total ?? 0
      ..index = grid.index.clamp(0, max(0, (list.total ?? 1) - 1))
      ..tool = stops.find(_stop) ?? _about.first;
    final cards = Window<_Card>();
    final note = add(track, 'type-label');
    final below = _BelowGrid(page, session, track, _around);
    void draw() {
      grid.total = list.total ?? 0;
      final isAbove = grid.part == GridPart.tools;
      final inset = isAbove ? _about.height : size('peek');
      track.style.transform = 'translateY(${inset - grid.first * height}px)';
      cards.show(grid.kept.where((i) => list[i] != null), (i) {
        final card = _Card(session, track, format, list[i]!, i, space / grid.columns, columns: grid.columns);
        card.root.style.top = '${size('gridTop') + height * (i ~/ grid.columns)}px';
        return card;
      }, (card) => card.remove());
      for (final i in grid.inSight(grid.first * height, height, heightOf('canvas') - inset - size('gridTop'))) {
        if (cards.has(i)) cards[i].load(session);
      }
      note.textContent = list.failure == null ? '' : t('try_again');
      if (isAbove) {
        _stop = stops.nameAt(grid.tool);
        page.select(stops.elements[grid.tool]);
      } else {
        page.select(cards.has(grid.index) ? cards[grid.index].root : note);
      }
      _lit = isAbove ? null : list[grid.index]?.id ?? _lit;
      _about.reveal(isAbove ? grid.tool : null);
      below.show(size('gridTop') + height * grid.rowCount, isNear: grid.first + grid.rows >= grid.rowCount);
    }

    Action listen() => list.revision.listen((_) => draw());
    var stop = listen();
    _relist = () {
      stop();
      list = _contents.list!;
      stop = listen();
      unawaited(list.visit(grid.index));
    };
    BaseItemDto? selected() => below.selected ?? (grid.part == GridPart.covers ? list[grid.index] : null);
    page
      ..hold = () {
        if (selected() case final entry?) _openMenu(entry);
      }
      ..press = (key) {
        if (key == Key.back) return page.back();
        final isLast = grid.part == GridPart.covers && grid.row + 1 == grid.rowCount;
        if (key == Key.ok) {
          if (grid.part == GridPart.tools) return stops.choose(grid.tool);
          final entry = selected();
          return entry == null ? unawaited(list.retry(grid.index)) : app.title(session, entry, show);
        }
        if (below.move(key, isLast: isLast)) return draw();
        final next = grid.part == GridPart.tools ? stops.lead(grid.tool, key) : null;
        if (next != null) {
          grid.tool = next;
        } else if (grid.part == GridPart.tools && key == Key.up) {
          return page.upToMusic();
        } else {
          grid.move(key, stops.elements.length);
          if (grid.part == GridPart.letters) grid.part = GridPart.covers;
        }
        unawaited(list.visit(grid.index));
        draw();
        below.look();
      }
      ..control = (request) {
        if (!request.isPlay) return;
        if (selected() case final entry?) return app.playCard(session, entry, show);
        if (_canPlay) _play();
      }
      ..leave = () {
        stop();
        below.close();
        cards.clear((card) => card.remove());
        _about.dispose();
      };
    draw();
    below.open(draw, isDown: () => grid.part == GridPart.covers);
    unawaited(list.visit(grid.index));
  }
}
