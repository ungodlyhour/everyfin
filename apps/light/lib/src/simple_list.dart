part of 'pages.dart';

/// Large pictures below a row of tabs: LargeList in the client. Whoever comes back to it finds it as it was.
abstract class _LargeList {
  _LargeList(this.app, this.session, this.back);

  final App app;
  final Session session;
  final Action back;

  String get title;
  String get titleStyle => 'type-whole';
  List<_Large> get tabs;
  int get trailing => 0;
  void choose(BaseItemDto item);

  /// Without this OK counts as soon as it goes down, however long somebody holds it.
  void Function(BaseItemDto)? get hold => null;
  void play(BaseItemDto item) => unawaited(app.tryStart(session, item, show));
  _Sheet newSheet(web.HTMLElement area, PagedList<BaseItemDto> items, int index) => _Sheet(this, area, items, index);

  /// Before there is a list, it is on its way, or [failure] is why there is none.
  bool isWaiting = false;
  Exception? failure;
  void retry() {}

  PagedList<BaseItemDto>? _items;
  PagedList<BaseItemDto>? get items => _items;
  set items(PagedList<BaseItemDto>? next) {
    _stopItems?.call();
    _items = next;
    _index = 0;
    if (page?.active ?? false) _listen();
  }

  Page? page;
  int _index = 0;

  /// Whether the remote is among the pictures, and not on the tabs.
  bool _isBelow = false;

  /// Which of the tabs it is on.
  int? _tab;
  _LargeButtons? _buttons;
  web.HTMLElement? _title, _area;
  _Sheet? _sheet;
  Action? _stopItems;
  late Object _seen = _now;
  Object get _now => (session.played, session.library.revision.value);

  void show() {
    final here = page = app.open('large-list', back);
    _buttons = null;
    _title = _area = null;
    _sheet = null;
    here
      ..press = _press
      ..repeat = _press
      ..hold = hold == null
          ? null
          : () {
              if (_sheet?.item case final item? when _isBelow) hold!(item);
            }
      ..whenBrowsing = () {
        _sheet?.draw();
        _light();
      }
      ..onChannel = (direction) {
        if (_isBelow) _sheet?.turn(direction);
      }
      ..control = (request) {
        if (request case ControlPress(
          button: ControlButton.play || ControlButton.playPause,
        ) when _isBelow && _sheet?.item != null) {
          play(_sheet!.item!);
        }
      }
      ..leave = () {
        _stopItems?.call();
        _sheet?.remove();
        _tab = _buttons?.at;
      };
    if (_seen != _now) {
      _seen = _now;
      _items?.refresh(firstOnly: true);
    }
    draw();
    _listen();
  }

  void _listen() {
    _stopItems?.call();
    _stopItems = _items?.revision.listen((_) => _sheet?.draw());
  }

  void draw() {
    final here = page!;
    if (!here.active) return;
    _sheet?.remove();
    _sheet = null;
    _title?.remove();
    _area?.remove();
    if (tabs.isEmpty) {
      _isBelow = true;
    } else {
      _buttons ??= _LargeButtons(here, here.root, kind: _LargeKind.tabs, trailing: trailing, at: _tab);
      _buttons!.draw(tabs, isWaiting: isWaiting);
    }
    if (title.isNotEmpty) _title = add(here.root, 'large-title $titleStyle', title);
    final area = _area = add(here.root, 'large-area');
    if (failure case final failure?) {
      _sign(area, failure);
    } else if (isWaiting) {
      add(area, 'empty type-heading', '…');
    } else if (_items case final items?) {
      _sheet = newSheet(area, items, _index);
      _sheet!
        ..waitForRest()
        ..visit();
    }
    _light();
  }

  web.HTMLElement? get _again => page!.root.querySelector('.large-area .button') as web.HTMLElement?;

  void _light() {
    if (_isBelow && _again == null && _sheet?.target == null) _isBelow = tabs.isEmpty;
    if (_isBelow) {
      _buttons?.leave();
      page!.select(_again ?? _sheet?.target);
    } else {
      _buttons?.enter();
    }
  }

  void _press(Key key) {
    if (key == Key.back) return back();
    if (!_isBelow) {
      if (key == Key.up) return page!.upToMusic();
      if (_buttons!.press(key) || key != Key.down) return;
      _isBelow = true;
      return _light();
    }
    final sheet = _sheet;
    if (key == Key.up && (sheet?.isAtTop ?? true)) {
      if (tabs.isEmpty) return page!.upToMusic();
      _isBelow = false;
      return _light();
    }
    if (key == Key.ok) {
      if (failure != null) return retry();
      if (sheet?.items.failure != null) return unawaited(sheet!.items.retry(sheet.grid.index));
      if (sheet?.item case final item?) choose(item);
      return;
    }
    sheet?.move(key);
  }
}

/// The pictures of a list, of which only those in sight and beside them are there.
class _Sheet {
  _Sheet(this.list, this.area, this.items, int index) {
    track = add(area, 'track');
    grid = LibraryGrid(columns: columns, rows: (_room / step).ceil())
      ..total = items.total ?? 0
      ..index = index;
  }

  final _LargeList list;
  final web.HTMLElement area;
  final PagedList<BaseItemDto> items;
  late final web.HTMLElement track;
  late final LibraryGrid grid;
  final _cards = Window<_SheetCard>();
  web.HTMLElement? _note;
  Timer? _rest;

  int get columns => size('largeColumns');
  int get apart => size('largeApart');
  late final int width = (widthOf('canvas') - 2 * size('gutter') - (columns - 1) * apart) ~/ columns;
  late final int height = width * 10 ~/ size('largeShape');
  late final int step = height + size('largeLabel') + size('gridGap');
  late final int _room = area.clientHeight - size('gridTop');
  int get _offset => grid.offset(step, _room - size('gridBottom') + size('gridGap'));

  Page get page => list.page!;
  BaseItemDto? get item => items[grid.index];
  bool get isAtTop => grid.row == 0;

  /// What the remote can be on.
  web.HTMLElement? get target =>
      _cards.has(grid.index) ? _cards[grid.index].root : _note?.querySelector('.button') as web.HTMLElement?;

  _SheetCard newCard(int index) => _LargeCard(this, items[index]!, index);

  void visit() {
    list._index = grid.index;
    unawaited(items.visit(grid.index));
    draw();
  }

  void waitForRest() {
    _rest?.cancel();
    _rest = Timer(delay('focusDuration'), _pictures);
  }

  void _pictures() {
    for (final index in grid.inSight(_offset, step, _room)) {
      if (_cards.has(index)) _cards[index].load(list.session);
    }
  }

  void draw() {
    if (!page.active) return;
    grid.total = items.total ?? 0;
    if (items.total != null) grid.jump(grid.index);
    if (_cards.values.any((card) => !identical(items[card.index], card.item))) _cards.clear((card) => card.remove());
    track.style.transform = 'translateY(-${_offset}px)';
    _cards.show(grid.kept.where((index) => items[index] != null), newCard, (card) => card.remove());
    _note?.remove();
    _note = null;
    if (item == null) {
      if (items.failure case final failure?) {
        _sign(_note = add(area, ''), failure);
      } else {
        _note = add(area, 'empty type-heading', items.total == 0 ? t('library_empty') : '…');
      }
    }
    if (_rest?.isActive != true) _pictures();
    if (page.press == list._press) list._light();
  }

  void move(Key key) {
    final before = grid.index;
    grid.move(key, 0, letters: false);
    grid.part = GridPart.covers;
    if (grid.index == before) return;
    area.classList.add('moving-row');
    waitForRest();
    visit();
  }

  void turn(int direction) {
    grid.page(direction);
    waitForRest();
    visit();
  }

  void remove() {
    _rest?.cancel();
    _cards.clear((card) => card.remove());
  }
}

abstract interface class _SheetCard {
  BaseItemDto get item;
  int get index;
  web.HTMLElement get root;
  void load(Session session);
  void remove();
}

class _LargeCard implements _SheetCard {
  _LargeCard(_Sheet sheet, this.item, this.index) : root = add(sheet.track, 'large-card') {
    root.style
      ..width = '${sheet.width}px'
      ..left = '${index % sheet.columns * (sheet.width + sheet.apart)}px'
      ..top = '${index ~/ sheet.columns * sheet.step}px';
    final frame = add(root, 'large')..style.height = '${sheet.height}px';
    _frame = add(frame, item.isTvChannel ? 'large-frame whole' : 'large-frame');
    if (_art == null) add(_frame, 'glyph movie');
    _width = sheet.width;
    _height = sheet.height;
    add(root, 'type-cardName', item.name ?? '');
    if (describeCard(item) case final detail?) add(root, 'type-cardNote', detail);
  }

  @override
  final BaseItemDto item;
  @override
  final int index;
  @override
  final web.HTMLElement root;
  late final web.HTMLElement _frame;
  late final int _width, _height;
  web.HTMLImageElement? _image;
  Artwork? get _art => item.channelLogo ?? item.wide ?? item.poster;

  @override
  void load(Session session) {
    if (_art case final art? when _image == null)
      _image = picture(_frame, art, session, pixels(_width), pixels(_height));
  }

  @override
  void remove() {
    _image?.removeAttribute('src');
    root.remove();
  }
}

extension on Titles {
  /// As pictures for somebody who sees them badly otherwise.
  Titles get enlarged => Titles(name, items, shelf: shelf, wide: true);
}

extension SimpleLists on App {
  void everything(Session session, Action back) => _Everything(this, session, back).open();

  Future<void> tryStart(Session session, BaseItemDto item, Action back) async {
    try {
      await startTitle(session, item, back);
    } on Exception catch (error) {
      if (this.session == session) _notice(current!, _explain(error));
    }
  }
}

/// Every library, Search and Settings: Everything in the client.
class _Everything extends _LargeList {
  _Everything(super.app, super.session, super.back);

  List<SimpleLibrary> _kinds = [];
  SimpleLibrary? _kind;

  /// Pictures and books wait for pages of their own.
  static bool _canShow(SimpleLibrary kind) =>
      kind != SimpleLibrary.photos && kind != SimpleLibrary.books || kind.kinds.any(LightPlatform.looks.contains);

  static String _iconOf(SimpleLibrary kind) => switch (kind) {
    SimpleLibrary.films || SimpleLibrary.videos || SimpleLibrary.musicVideos => 'movie',
    SimpleLibrary.series => 'series',
    SimpleLibrary.channels => 'liveTv',
    SimpleLibrary.music || SimpleLibrary.songs => 'music',
    SimpleLibrary.photos => 'photo',
    SimpleLibrary.books => 'book',
    SimpleLibrary.playlists => 'playlist',
    SimpleLibrary.collections => 'collection',
    SimpleLibrary.folders => 'folder',
    SimpleLibrary.trailers => 'trailer',
  };

  @override
  String get title => _kind == null ? '' : describeWhole(_kind!);

  @override
  int get trailing => 2;

  @override
  List<_Large> get tabs => [
    for (final kind in _kinds)
      _large(describeLibrary(kind), () => _show(kind), icon: _iconOf(kind), isOn: kind == _kind),
    _large(t('search'), () => app.searchPage(session, show), icon: 'search'),
    _large(t('settings'), () => app.settings(session, show), icon: 'settings', isQuiet: true),
  ];

  void open() {
    isWaiting = true;
    show();
    unawaited(_find());
  }

  Future<void> _find() async {
    try {
      final kinds = (await session.simple.otherLibraries()).where(_canShow).toList();
      isWaiting = false;
      failure = null;
      _kinds = kinds;
      if (_kind == null && kinds.isNotEmpty) return _show(kinds.first);
    } on Exception catch (error) {
      isWaiting = false;
      failure = error;
    }
    draw();
  }

  @override
  void retry() {
    failure = null;
    isWaiting = true;
    _isBelow = false;
    draw();
    unawaited(_find());
  }

  void _show(SimpleLibrary kind) {
    if (_kind != kind) {
      _kind = kind;
      items = kind == SimpleLibrary.channels
          ? session.liveTv.listChannels(byName: true)
          : session.library.list(kind.query);
    }
    draw();
  }

  @override
  void choose(BaseItemDto item) => app.title(session, item, show);

  @override
  void Function(BaseItemDto) get hold =>
      (item) => item.isTvChannel ? _channelMenu(item) : app.itemMenu(session, item, show);

  void _channelMenu(BaseItemDto channel) {
    final form = _choices(page!, channel.name ?? '');
    void option(String icon, String label, Action choose) => add(form.button(label, choose), 'glyph $icon');
    if (session.profile.canPlayMedia) option('play', t('watch'), () => choose(channel));
    option(
      channel.isFavorite ? 'favorite' : 'favoriteBorder',
      channel.isFavorite ? t('favorite_remove') : t('favorite_add'),
      () => form.submit(() async {
        await session.library.setFavorite(channel.id!, isFavorite: !channel.isFavorite);
        if (form.page.active) show();
      }),
    );
    if (!session.care.canPut(channel)) return;
    option('home', t('care_more'), () {
      form.page.back();
      unawaited(app.openCare(session, show, title: channel));
    });
  }
}
