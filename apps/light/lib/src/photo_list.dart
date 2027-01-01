part of 'pages.dart';

extension PhotoPlaces on App {
  void photoLibrary(Session session, BaseItemDto view, Action back) => _PhotoTabs(this, session, view, back).open();

  void photoFolder(Session session, BaseItemDto folder, Action back) => _PhotoList(this, session, folder, back).show();
}

class _PhotoTabs extends _TabbedPlace {
  _PhotoTabs(super.app, super.session, super.view, super.back);

  late final _all = describePhotoTabs();

  @override
  late final tabs = [for (final (:id, :label, kind: _) in _all) (id: id, label: label)];

  @override
  void open() => _PhotoList(app, session, view, back, tabs: this, kind: _all[index].kind).show();
}

/// Photos, albums and videos of a library or a folder, with the slideshow, their order and the favourites above.
class _PhotoList {
  _PhotoList(this.app, this.session, this.parent, this.back, {this.tabs, this.kind});

  final App app;
  final Session session;
  final BaseItemDto parent;
  final Action back;

  /// Above the pictures of a library. Without them it is a page of its own.
  final _PhotoTabs? tabs;

  /// Null for a folder as it is.
  final BaseItemKind? kind;

  Photos get photos => session.photos;
  bool get _isVideos => kind == BaseItemKind.video;
  bool _isFavoritesOnly = false;
  bool _isGathering = false;
  bool _isAbove = false;
  int _tool = 0;
  int _index = 0;
  final _walk = PhotoWalk();
  late var _items = session.library.list(_query);
  late var _order = photos.preferences.order.value;
  late var _shown = session.library.revision.value;

  ItemQuery get _query =>
      photos.query(parentId: parent.id, kinds: [?kind], isRecursive: kind != null, isFavoritesOnly: _isFavoritesOnly);

  int get _total => _items.total ?? 0;

  /// Nothing of the old list is of use in another order.
  void _startOver() {
    _items = session.library.list(_query);
    _order = photos.preferences.order.value;
    _index = 0;
    show();
  }

  late Page _page;
  late _Options _menu;
  late web.HTMLElement _area, _note, _track;
  late List<({web.HTMLElement button, Action run})> _tools;
  final _tiles = Window<_PhotoTile>();
  Timer? _rest;
  late int _columns;
  late double _step;

  static final _line = size('photoHeight') + size('photoGap');

  void show() {
    // Somebody may have chosen another one in a folder.
    if (_order != photos.preferences.order.value) return _startOver();

    final page = _page = app.open(tabs == null ? 'library photos alone' : 'library photos', back);
    _menu = _Options(page, 'library-options');
    if (tabs == null) _corner(page, session);
    final bar = add(page.root, 'tools');
    if (tabs == null) add(bar, 'type-title', parent.name);
    _tools = _addTools(add(bar, 'tool-buttons'));
    _area = add(page.root, 'photo-grid');
    _track = add(_area, 'track');
    _note = add(_area, 'empty');
    final room = widthOf('canvas') - 2 * size('gutter') + size('photoGap');
    _columns = max(size('photoColumns'), (room / (size('photoWidth') + size('photoGap'))).round());
    _step = room / _columns;
    _area.style.setProperty('--tiles', '$_columns');

    final stops = [
      _items.revision.listen((_) {
        _tiles.drop((tile) => !identical(_items[tile.index], tile.item), (tile) => tile.remove());
        _draw();
      }),
      session.library.revision.listen((_) => _renew()),
    ];
    page
      ..press = _press
      ..isBegun = (() => _menu.open)
      ..repeat = ((key) => tabs?.above == true ? page.press(key) : _press(key, isRepeat: true))
      ..hold = (() => _item == null ? null : app.itemMenu(session, _item!, show))
      ..leave = () {
        for (final stop in stops) {
          stop();
        }
        _rest?.cancel();
        _tiles.clear((tile) => tile.remove());
      };
    tabs?.attach(page, () {
      _isAbove = _items.total == 0;
      _draw();
    });
    _renew();
    _draw();
  }

  void _renew() {
    final latest = session.library.revision.value;
    if (_shown != latest) {
      _shown = latest;
      _items.refresh(firstOnly: true);
    }
    unawaited(_items.visit(_index));
  }

  BaseItemDto? get _item => _items[_index];

  List<({web.HTMLElement button, Action run})> _addTools(web.Element parent) {
    final tools = <({web.HTMLElement button, Action run})>[];
    void tool(String label, Action run, {String? icon, bool isOn = false}) {
      final button = add(parent, isOn ? 'button on' : 'button');
      if (icon != null) add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
      tools.add((button: button, run: run));
    }

    if (!_isVideos) {
      tool(t('slideshow'), () => _startShow(isShuffled: false), icon: 'slideshow');
      tool(t('shuffle'), () => _startShow(isShuffled: true), icon: 'shuffle');
    } else if (session.profile.canPlayMedia) {
      tool(t('play_all'), () => _playVideos(isShuffled: false), icon: 'play');
      tool(t('shuffle'), () => _playVideos(isShuffled: true), icon: 'shuffle');
    }
    tool('${t('sort')}: ${describePhotoOrder(photos.preferences.order.value)}', _chooseOrder);
    tool(
      t('favorites'),
      () {
        _isFavoritesOnly = !_isFavoritesOnly;
        _startOver();
      },
      icon: _isFavoritesOnly ? 'favorite' : 'favoriteBorder',
      isOn: _isFavoritesOnly,
    );
    return tools;
  }

  void _tell() {
    if (_total > 0) return _say(_note, '');
    if (_items.failure case final failure?) return _sign(_note, failure);
    if (_items.total == null) return _await(_note);
    _say(_note, _isFavoritesOnly ? t('favorites_empty') : t('library_empty'));
  }

  void _draw() {
    if (!_page.root.isConnected) return;
    if (_total > 0) _index = _index.clamp(0, _total - 1);
    if (_items.total == 0) _isAbove = true;
    _tell();
    final rows = (_total + _columns - 1) ~/ _columns;
    final room = heightOf('canvas') - _area.offsetTop;
    // One line stays in sight above the highlight.
    final end = max(0, rows * _line - size('photoGap') + size('photoTop') + size('photoEnd') - room);
    final offset = min(max(0, (_index ~/ _columns - 1) * _line), end);
    _track.style.transform = 'translateY(-${offset}px)';
    final first = offset ~/ _line;
    final last = (offset + room) ~/ _line;
    Iterable<int> lines(int from, int to) sync* {
      for (var i = max(0, from) * _columns; i < min(_total, (to + 1) * _columns); i++) {
        yield i;
      }
    }

    _tiles.show(
      lines(first - 1, last + 1),
      (i) => _PhotoTile(_track, _items[i], i, left: _step * (i % _columns), top: _line * (i ~/ _columns)),
      (tile) => tile.remove(),
    );
    if (!_menu.open && tabs?.above != true) {
      if (_isAbove) {
        _page.select(_tools[_tool].button);
      } else {
        _page.select(_total == 0 ? _lit(_note) : _tiles[_index].root);
      }
    }
    if (_rest?.isActive == true) return;
    for (final i in lines(first, last)) {
      if (_items[i] == null) {
        unawaited(_items.ensure(i));
      } else {
        _tiles[i].load(session);
      }
    }
  }

  /// What passes by while a key is held is never asked for.
  void _waitForRest() {
    _rest?.cancel();
    _rest = Timer(delay('focusDuration'), _draw);
  }

  void _press(Key key, {bool isRepeat = false}) {
    if (_menu.open) {
      _menu.press(key);
      if (_page.active && !_menu.open) _draw();
      if (!_menu.open) _page.whenBrowsing?.call();
      return;
    }
    if (key == Key.back) return back();
    _isAbove ? _pressAbove(key) : _pressPictures(key, isRepeat: isRepeat);
    if (_page.active && tabs?.above != true) _draw();
  }

  void _pressAbove(Key key) {
    switch (key) {
      case Key.up:
        tabs == null ? _page.upToMusic() : tabs!.focus();
      case Key.down when _items.total != 0:
        _isAbove = false;
      case Key.left || Key.right:
        _tool = (_tool + (key == Key.left ? -1 : 1)).clamp(0, _tools.length - 1);
      case Key.ok:
        _tools[_tool].run();
      default:
        break;
    }
  }

  void _pressPictures(Key key, {required bool isRepeat}) {
    if (key == Key.ok) {
      _item == null ? unawaited(_items.retry(_index)) : _open(_item!);
      return;
    }

    final next = _walk.step(
      _index,
      total: _total,
      columns: _columns,
      right: switch (key) {
        Key.left => -1,
        Key.right => 1,
        _ => 0,
      },
      down: switch (key) {
        Key.up => -1,
        Key.down => 1,
        _ => 0,
      },
      isRepeat: isRepeat,
    );
    if (next == null) {
      _isAbove = key == Key.up;
    } else if (next != _index) {
      _index = next;
      _waitForRest();
      unawaited(_items.visit(next));
    }
  }

  void _open(BaseItemDto item) {
    if (item.isPhotoFolder) return app.photoFolder(session, item, show);
    if (item.type != BaseItemKind.photo) return app.title(session, item, show);
    final from = _index;
    _PhotoViewer(
      app,
      session,
      show,
      first: item,
      small: _tiles[from].release(),
      load: () => photos.reelAt(item, list: _query, guess: from),
      // The highlight follows to the last picture seen.
      onMove: (steps) => _index = max(0, from + steps),
    ).open();
  }

  void _startShow({required bool isShuffled}) => _PhotoViewer(
    app,
    session,
    show,
    isRunning: true,
    // Folders come first, so the first one tells.
    load: () => photos.reelOf(_query, hasFolders: _items[0]?.isPhotoFolder ?? false, isShuffled: isShuffled),
  ).open();

  Future<void> _playVideos({required bool isShuffled}) async {
    if (_isGathering) return;
    _isGathering = true;
    final (page, focus) = (_page, _page.focus);
    try {
      final videos = await photos.getVideos(_query, isShuffled: isShuffled);
      // Somebody may have gone elsewhere meanwhile.
      if (!page.active || session.hidden || page.focus != focus) return;
      if (videos.isEmpty) return _notice(page, t('nothing_to_play'));
      app.watchAll(session, Lineup(videos), () {
        session.watched();
        show();
      }, shuffle: false);
    } on Exception catch (error) {
      if (page.active) _notice(page, _explain(error));
    } finally {
      _isGathering = false;
    }
  }

  void _chooseOrder() {
    final order = photos.preferences.order;
    _menu.show(t('sort'), [
      for (final choice in PhotoOrder.values)
        (
          name: describePhotoOrder(choice),
          on: choice == order.value,
          choose: () {
            if (choice == order.value) return;
            order.value = choice;
            _startOver();
          },
        ),
    ]);
  }
}

/// One picture, video or folder.
class _PhotoTile {
  _PhotoTile(web.Element parent, this.item, this.index, {required double left, required int top})
    : root = add(parent, 'card photo-tile') {
    root.style
      ..left = '${left}px'
      ..top = '${top}px';
    _frame = add(root, 'frame');
    final item = this.item;
    if (item == null) {
      root.classList.add('waiting');
      return;
    }

    final isFolder = item.isPhotoFolder;
    final isVideo = item.type == BaseItemKind.video;
    if (item.wide == null) {
      final label = isFolder
          ? add(_frame, 'placeholder')
          : add(_frame, 'placeholder type-small missing-cover', item.name);
      add(label, 'glyph ${isFolder ? 'folder' : (isVideo ? 'movie' : 'photo')}');
    }
    if (item.isFavorite) add(_frame, 'heart glyph favorite');
    if (isFolder || isVideo) {
      final strip = add(_frame, 'photo-strip type-small');
      add(strip, 'glyph ${isFolder ? 'folder' : 'play'}');
      add(strip, 'words', isFolder ? item.name : (item.runtime == null ? '' : formatClock(item.runtime!)));
    }
    if (item.progress case final progress?) {
      add(add(_frame, 'progress'), 'done').style.width = '${progress * 100}%';
    }
  }

  /// Null while it is still loading.
  final BaseItemDto? item;
  final int index;
  final web.HTMLElement root;
  late final web.HTMLElement _frame;
  web.HTMLImageElement? _image;

  void load(Session session) {
    if (_image != null) return;
    if (item?.wide case final art?) {
      // By the width alone, because an upright photo fills the tile too.
      _image = _pictureAt(
        _frame,
        art.uri(session.client, width: pixels(size('photoWidth'))),
        session.platform.missedPictures,
      );
    }
  }

  /// Hands over its picture, for whoever shows it until the large one is there.
  web.HTMLImageElement? release() {
    final image = _image;
    _image = null;
    return image;
  }

  void remove() {
    _image?.removeAttribute('src');
    root.remove();
  }
}
