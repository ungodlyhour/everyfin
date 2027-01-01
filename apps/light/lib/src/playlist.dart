part of 'pages.dart';

extension PlaylistPage on App {
  void playlist(Session session, BaseItemDto card, Action back) {
    final place = _PlaylistPlace(this, session, card.id!, back);
    load(
      () => _Latest.load(session, place.find),
      place.arrive,
      back,
      meanwhile: () {
        final page = open('playlist', back);
        _PlaylistPlace.split(page, session, card).wait();
        return page;
      },
    );
  }
}

typedef _Listed = ({BaseItemDto list, PlaylistAccess access, PagedList<BaseItemDto> entries});

/// Everything in a playlist, in its order: PlaylistScreen in the client. OK plays from there on.
class _PlaylistPlace {
  _PlaylistPlace(this.app, this.session, this._id, this.back);

  final App app;
  final Session session;
  final String _id;
  final Action back;
  late _Latest<_Listed> _latest;
  late _Split _split;
  late Page _page;
  final _rows = Window<web.HTMLElement>();
  int _index = 0;
  late bool _isBeside = _total == 0;
  int _option = 0;

  /// The entry that somebody carries to another place, and where it is in [_entries]. Once they have let go of it, also
  /// where it belongs, for as long as the list does not say so itself.
  ({BaseItemDto entry, int from, int? to})? _move;
  bool get _isCarrying => _move != null && _move!.to == null;

  Playlists get _lists => session.playlists;
  BaseItemDto get _list => _latest.found.list;
  PlaylistAccess get _access => _latest.found.access;
  PagedList<BaseItemDto> get _entries => _latest.found.entries;
  int get _total => _entries.total ?? 0;
  bool get _isHeard => _list.isHeard;
  int get _height => size(_isHeard ? 'songCover' : 'entryHeight');
  int get _step => _height + size('listExtra');

  /// The entries around the one somebody is on come with it, so nothing goes blank when the playlist is another one.
  Future<_Listed> find() async {
    final entries = _lists.entries(_id);
    final ((list, access), _) = await _both(
      _both(session.library.getItem(_id), _lists.getAccess(_id)),
      _loadAround(entries, () => _index),
    );
    return (list: list, access: access, entries: entries);
  }

  void arrive(_Latest<_Listed> latest) {
    _latest = latest;
    show();
  }

  void show() {
    _latest.resume(_mark);
    _move = null;
    final page = _page = app.open(_isHeard ? 'playlist heard' : 'playlist', back);
    _index = _index.clamp(0, max(0, _total - 1));
    if (_total == 0) _isBeside = true;
    _split = split(page, session, _list, [
      plural('items', _total),
      if (_list.runtime case final duration? when duration > Duration.zero) formatRuntime(duration),
    ]);
    _addOptions();
    _option = min(_option, _split.options.length - 1);
    if (_total == 0) _split.tell(_access.canEdit ? t('playlist_empty') : t('nothing_in_it'));
    var entries = _entries;
    Action listen() => entries.revision.listen((_) => _draw(isNew: true));
    var stopEntries = listen();
    final stop = _latest.follow(
      page,
      mark: _mark,
      say: (found) => [
        _visible(found.list),
        found.access.canEdit,
        found.access.isOwner,
        _visibleIn(found.entries, _index),
      ],
      show: show,
      onSame: () {
        if (identical(entries, _entries)) return;
        stopEntries();
        entries = _entries;
        stopEntries = listen();
        _move = null;
        _draw(isNew: true);
        unawaited(entries.visit(_index));
      },
    );
    page
      ..resume = show
      ..press = _press
      ..isBegun = (() => _isCarrying)
      ..hold = () {
        if (_isCarrying) return;
        if (_entryAt(_index) case final entry?) app.itemMenu(session, entry, show, special: _choicesFor(entry));
      }
      ..control = (request) {
        if (request.isPlay && _total > 0 && !_isCarrying) _start(_isBeside ? 0 : _index);
      }
      ..leave = () {
        stop();
        stopEntries();
        _rows.clear((line) => line.remove());
      };
    _draw();
    unawaited(_entries.visit(_index));
  }

  static _Split split(Page page, Session session, BaseItemDto list, [List<String> facts = const []]) => _Split(
    page,
    session,
    art: list.poster,
    icon: 'playlist',
    shape: 'splitSquare',
    kicker: t('playlist'),
    title: list.name,
    facts: facts.join(' · '),
  );

  /// Nothing here shows what the server says of an entry.
  static _Listed _mark(_Listed found, LibraryChange change) =>
      (list: change.applyTo(found.list), access: found.access, entries: found.entries);

  void _addOptions() {
    if (_total > 0 && session.profile.canPlayMedia) {
      _split
        ..option('play', t('play'), () => _start(0))
        ..option('shuffle', t('shuffle'), () => app.playList(session, _list, show, shuffle: true));
    }
    _split.option(
      'more',
      t('more'),
      () => app.itemMenu(
        session,
        _list,
        show,
        pageId: _id,
        special: [
          app.favoriteChoice(session, _list, show),
          if (_access.canEdit) ...[
            (icon: 'edit', label: t('rename'), choose: _rename),
            (icon: 'group', label: t('playlist_access'), choose: () => app.playlistAccess(session, _list, show)),
          ],
        ],
      ),
    );
  }

  void _rename() => _askForName(
    _page,
    t('playlist_name'),
    (name) => name == _list.name ? Future.value() : _lists.rename(_id, name),
    show,
    initial: _list.name ?? '',
  );

  void _start(int from) {
    if (!session.profile.canPlayMedia) return;
    final (at, entry) = (_sourceOf(from), _entryAt(from));
    if (_isHeard) {
      unawaited(app.stripFor(session).playFrom(_entries, at));
    } else if (entry != null || from == 0) {
      app.playList(session, _list, show, index: from, entry: entry);
    } else {
      unawaited(_entries.retry(at));
    }
  }

  List<MenuChoice> _choicesFor(BaseItemDto entry) => [
    if (session.profile.canPlayMedia) (icon: 'playlist', label: t('play_from_here'), choose: () => _start(_index)),
    if (_access.canEdit) ...[
      if (_total > 1 && _move == null) (icon: 'move', label: t('move'), choose: () => _lift(entry)),
      if (_total > shortPlaylist && _move == null) ...[
        if (_index > 0) (icon: 'moveToTop', label: t('move_to_top'), choose: () => _moveTo(entry, 0)),
        if (_index < _total - 1) (icon: 'moveToEnd', label: t('move_to_end'), choose: () => _moveTo(entry, _total - 1)),
      ],
      (
        icon: 'playlistRemove',
        label: t('remove_from_playlist'),
        choose: () => unawaited(_attempt(_page, () => _lists.remove(_id, itemId: entry.id!, index: _index))),
      ),
    ],
  ];

  void _lift(BaseItemDto entry) {
    _move = (entry: entry, from: _index, to: null);
    _draw(isNew: true);
  }

  void _moveTo(BaseItemDto entry, int to) {
    _move = (entry: entry, from: _index, to: null);
    _index = to;
    unawaited(_place());
  }

  /// Until the server has done it, the list looks as if it had.
  Future<void> _place() async {
    final (:entry, :from, to: _) = _move!;
    final (page, to, at) = (_page, _index, _findPlace(entry, from));
    _move = (entry: entry, from: from, to: to);
    _draw(isNew: true);
    var hasWorked = false;
    if (from != to) {
      await _attempt(page, () async {
        await _lists.move(_id, itemId: entry.id!, from: from, to: at);
        await _latest.settled;
        hasWorked = true;
      });
    }
    if (!hasWorked) {
      _move = null;
      _index = from;
    } else if (!identical(_latest.newest.entries, _entries)) {
      _index = at;
    }
    if (!page.root.isConnected) return;
    _draw(isNew: true);
    page.goOn();
  }

  /// Where [entry] belongs in the list as it is by now, when it stands where somebody carried it. Another device can have
  /// taken out what came before. What it stands behind says where that is.
  int _findPlace(BaseItemDto entry, int from) {
    final latest = _latest.newest.entries;
    final before = _index == 0 ? null : _entryAt(_index - 1)?.id;
    if (before == null || identical(latest, _entries)) return _index;
    final at = latest.find((other) => other.id == before, near: _index);
    if (at == null) return _index;
    final own = latest.find((other) => other.id == entry.id, near: from) ?? from;
    return at < own ? at + 1 : at;
  }

  /// Where in [_entries] that is what stands at the place [i].
  int _sourceOf(int i) {
    if (_move == null) return i;
    final (:from, :to, entry: _) = _move!;
    final at = to ?? _index;
    if (i == at) return from;
    if (i >= from && i < at) return i + 1;
    if (i > at && i <= from) return i - 1;
    return i;
  }

  /// What stands at the place [i]. The list may have let go of what somebody carries far away.
  BaseItemDto? _entryAt(int i) {
    final at = _sourceOf(i);
    return at == _move?.from ? _move!.entry : _entries[at];
  }

  web.HTMLElement _newRow(int i) {
    final entry = _entryAt(i);
    final web.HTMLElement line;
    if (entry == null) {
      line = add(_split.track, 'card entry waiting');
      if (_entries.failure != null) add(line, 'type-label', t('try_again'));
    } else {
      final caption = entry.isSong
          ? (title: entry.name ?? '', detail: [...entry.artists.take(2), ?entry.album].join(' · '))
          : captionAnywhere(entry);
      final isLifted = _isCarrying && i == _index;
      line = _split.row(
        entry,
        art: _isHeard ? entry.poster : entry.wide,
        shape: (width: _isHeard ? _height : size('entryWidth'), height: _height),
        title: caption.title,
        detail: isLifted ? t('move_help') : caption.detail,
        length: switch (entry.runtime) {
          final duration? => _isHeard ? formatClock(duration) : formatRuntime(duration),
          null => null,
        },
      );
      if (isLifted) line.classList.add('lifted');
    }
    return line..style.top = '${i * _step}px';
  }

  void _draw({bool isNew = false, bool moving = false}) {
    if (isNew) _rows.clear((line) => line.remove());
    final strip = _split.scroll(_index, count: _total, step: _step);
    _rows.show(strip.kept, _newRow, (line) => line.remove());
    _split.loadCovers(moving: moving);
    _page.select(_isBeside ? _split.reveal(_option) : _rows[_index]);
  }

  void _press(Key key) => _isCarrying ? _carry(key) : _browse(key);

  void _carry(Key key) {
    switch (key) {
      case Key.back:
        _index = _move!.from;
        _move = null;
        unawaited(_entries.visit(_index));
        _draw(isNew: true);
        return _page.goOn();
      case Key.ok:
        return unawaited(_place());
      case Key.up || Key.down:
        _go(key);
      default:
        return;
    }
    _draw(isNew: true, moving: true);
  }

  void _browse(Key key) {
    switch (key) {
      case Key.back:
        return back();
      case Key.ok:
        return _isBeside ? _split.options[_option].invoke() : _start(_index);
      case Key.up when (_isBeside ? _option : _index) == 0:
        return _page.upToMusic();
      case Key.up || Key.down when _isBeside:
        _option = min(_option + (key == Key.up ? -1 : 1), _split.options.length - 1);
      case Key.up || Key.down:
        _go(key);
      case Key.right when _total > 0:
        _isBeside = false;
      case Key.left:
        _isBeside = true;
      default:
        return;
    }
    _draw(moving: true);
  }

  void _go(Key key) {
    _index = (_index + (key == Key.up ? -1 : 1)).clamp(0, _total - 1);
    unawaited(_entries.visit(_index));
  }
}
