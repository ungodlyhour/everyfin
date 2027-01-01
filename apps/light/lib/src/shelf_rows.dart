part of 'pages.dart';

/// Whether [item] leads somewhere here. There are no books, and not everybody may watch television.
bool _canReach(Session session, BaseItemDto item) {
  if (item.isOutside) return true;
  final canWatchLive = session.profile.policy?.enableLiveTvAccess == true && session.profile.canPlayMedia;
  if (item.isProgramme) return item.channelId != null && canWatchLive;
  if (item.isTvChannel) return canWatchLive;
  return session.platform.canOpen(item) || canListen(item);
}

/// The places that [shelf] holds open until it has answered.
Titles _openPlaces(Session session, Shelf shelf) {
  final row = Titles.fromShelf(session, shelf, const []);
  final failure = shelf.failure.value;
  final count = (widthOf('canvas') - size('gutter')) ~/ (row.width + size('cardGap'));
  return Titles(
    row.name,
    List.filled(count, BaseItemDto.of()),
    note: failure == null ? null : problem(failure),
    shelf: shelf,
    wide: row.wide,
    square: row.square,
    waiting: true,
  );
}

/// Rows that load by themselves, one below the other as they come: ShelvesView in the client. It outlives the pages that
/// it is on, and has the highlight where it was.
class _ShelfRows {
  /// [ask] is for rows that have to be asked for first, such as those for each genre.
  _ShelfRows(
    this.session, {
    Future<List<Shelf>> Function()? ask,
    required this.describeEmpty,
    required this.resume,
    this.dress = _asItIs,
    this.width,
  }) : _ask = ask;

  final Session session;
  final Future<List<Shelf>> Function()? _ask;
  final String Function() describeEmpty;

  /// Comes back to the page with these rows from whatever was opened here.
  final Action resume;
  final Titles Function(Titles row) dress;
  final int Function()? width;
  static Titles _asItIs(Titles row) => row;

  /// What stands above them.
  List<Titles> above = const [];

  /// Hears before something of a row is opened. Null is all of the row.
  void Function(BaseItemDto? item)? onOpen;

  /// For what is in a row of buttons.
  void Function(Titles row, int column)? onButton;

  Shelves _shelves = Shelves();
  Shelves get shelves => _shelves;
  bool _hasAsked = false;
  bool _isAsking = false;
  Object? _failure;

  List<Titles> _rows = [];
  Remote _remote = Remote([1]);
  final _made = <Shelf, ({List<BaseItemDto>? items, Exception? failure, Titles? row})>{};
  late var _seen = _latest;
  Record get _latest => (session.played, session.library.revision.value);

  late Page _page;
  late web.HTMLElement _note;
  late bool Function() _isLit;
  Cards? _cards;
  Timer? _calm;
  Action _stop = () {};
  _WhileSeen? _visits;

  App get _app => _page.app;
  bool get hasRows => _rows.isNotEmpty;

  /// Whether there is anything for the remote. A note without a button is nothing to go to.
  bool get hasStop => hasRows || _hasFailed;
  bool get _hasFailed => _failure != null || _shelves.failure != null;

  /// What the highlight is on, if it is on a card.
  BaseItemDto? get selected {
    if (!hasRows || _isButton) return null;
    final item = _cards!.selected;
    return item.id == null ? null : item;
  }

  Titles get _row => _rows[_remote.row - 1];
  bool get _isButton => _row.strip;

  /// Shows them on [page]. While [isLit] says so they have the highlight.
  void open(Page page, {bool Function()? isLit}) {
    _page = page;
    _isLit = isLit ?? () => true;
    _note = add(page.root, 'empty');
    _cards = null;
    _follow();
    final hasChanged = _seen != _latest;
    _seen = _latest;
    _visits = _WhileSeen(page, every: () => retryDelay, onTurn: _tryAgain);
    if (_ask != null && !_hasAsked) unawaited(_askNow());
    if (hasChanged) unawaited(_shelves.renew());
    _update();
  }

  void close() {
    _stop();
    _calm?.cancel();
    _visits?.stop();
    _cards?.dispose();
    _cards = null;
  }

  /// Shows others. The highlight begins with the first of them, unless there are the same ones among them.
  void show(Shelves shelves) {
    if (_shelves == shelves) return;
    _shelves = shelves;
    _made.clear();
    _follow();
    _update();
  }

  void startOver() {
    if (hasRows) _remote.row = 1;
    for (var row = 1; row <= _rows.length; row++) {
      _remote.remember(row, 0);
    }
  }

  void _follow() {
    _stop();
    final stops = [
      _shelves.revision.listen((_) => _later()),
      session.library.revision.listen((_) {
        _seen = _latest;
        unawaited(_shelves.refresh(session.library.change));
      }),
    ];
    _stop = () {
      for (final stop in stops) {
        stop();
      }
      _stop = () {};
    };
  }

  /// The first rows are there at once. What comes after them is drawn together.
  void _later() {
    if (!hasRows) return _update();
    if (_calm?.isActive != true) _calm = Timer(delay('restDelay'), _update);
  }

  /// Nothing else comes that would have to be drawn together with the last rows.
  void settle() {
    if (_calm?.isActive == true) _update();
  }

  Future<void> _askNow() async {
    if (_isAsking) return;
    _isAsking = true;
    try {
      _shelves.show(await _ask!());
      _hasAsked = true;
      _failure = null;
    } on Exception catch (error) {
      _failure = error;
    } finally {
      _isAsking = false;
    }
    if (_page.root.isConnected) _update();
  }

  void _tryAgain() {
    if (_failure is ServerUnreachable) return unawaited(_askNow());
    unawaited(_shelves.retry());
  }

  Titles? _rowOf(Shelf shelf) {
    final (items, failure) = (shelf.items.value, shelf.failure.value);
    final made = _made[shelf];
    if (made != null && made.items == items && made.failure == failure) return made.row;
    final row = _newRow(shelf, items);
    _made[shelf] = (items: items, failure: failure, row: row);
    return row;
  }

  Titles? _newRow(Shelf shelf, List<BaseItemDto>? items) {
    if (_SearchOutside.has(shelf)) {
      final row = _outsideTitles(session, shelf);
      return row.items.isEmpty ? null : row;
    }

    if (items == null) return dress(_openPlaces(session, shelf));
    final shown = [...items.where((item) => _canReach(session, item))];
    final isPart = shelf.kind == ShelfKind.genre || shelf.hasMore;
    if (shown.isEmpty) return null;
    return dress(Titles.fromShelf(session, shelf, shown, showAll: isPart && shelf.all != null));
  }

  static bool _isSame(Titles one, Titles other) =>
      identical(one.shelf, other.shelf) && one.extent == other.extent && one.strip == other.strip;

  /// Draws what is new. Rows that stay where they are keep their cards, also under a menu.
  void _update() {
    _calm?.cancel();
    if (!_page.root.isConnected) return;
    final shown = _shelves.visible.value;
    final rows = [...above, for (final shelf in shown ?? const <Shelf>[]) ?_rowOf(shelf)];
    if (_cards case final cards? when _canStay(rows)) {
      for (final (index, row) in rows.take(_rows.length).indexed) {
        if (!identical(row, _rows[index])) cards.replace(index, row);
      }
      if (rows.length > _rows.length) cards.append(rows.skip(_rows.length).toList());
    } else {
      _cards?.dispose();
      _cards = null;
      if (rows.isNotEmpty) {
        _remote = _rows.isEmpty ? Remote([1, for (final row in rows) row.items.length], row: 1) : _places(rows);
        _rows = rows;
        _draw();
      }
      _rows = rows;
    }
    _tell(isWaiting: shown == null && !_hasFailed);
  }

  /// Whether the rows that are there only change, or have others after them.
  bool _canStay(List<Titles> rows) =>
      rows.length >= _rows.length &&
      _rows.indexed.every((at) => at.$2.strip ? identical(at.$2, rows[at.$1]) : _isSame(at.$2, rows[at.$1]));

  Remote _places(List<Titles> rows) => _keepPlaces(_remote, _rows, rows, buttons: 1)..row = _place(rows);

  int _place(List<Titles> rows) {
    final before = _row;
    final at = rows.indexWhere((row) => row.strip ? row.name == before.name : identical(row.shelf, before.shelf));
    return at < 0 ? _remote.row.clamp(1, rows.length) : at + 1;
  }

  void _draw() {
    _cards = Cards(_page, session, _remote, _rows, [], bind: false, width: width?.call())
      ..isLit = _isLit
      ..onNear = ((row) {
        if (row.waiting) unawaited(row.shelf!.ensure());
      })
      ..draw();
  }

  void _tell({required bool isWaiting}) {
    if (hasRows) {
      _say(_note, '');
    } else if (_failure ?? _shelves.failure case final failure?) {
      _sign(_note, failure);
    } else if (isWaiting) {
      _await(_note);
    } else {
      _say(_note, describeEmpty());
    }
    if (!hasRows && _isLit()) _page.select(_lit(_note));
  }

  /// What is said about the titles in sight may have changed.
  void refresh() => _cards?.refresh();

  /// Puts the highlight where it was among them.
  void select() {
    if (_cards case final cards?) return cards.draw();
    _page.select(_lit(_note));
  }

  /// Returns whether [key] did something here. Otherwise it leads on to what is around the rows.
  bool press(Key key) {
    if (key == Key.ok) {
      _choose();
      return true;
    }

    final cards = _cards;
    if (cards == null || key == Key.up && _remote.row == 1 || !_remote.move(key)) return false;
    cards.draw(moving: true);
    return true;
  }

  void _choose() {
    if (!hasRows) {
      if (_failure != null) return unawaited(_askNow());
      if (_hasFailed) unawaited(_shelves.load());
      return;
    }

    final row = _row;
    if (_isButton) return onButton!(row, _remote.column);
    if (row.waiting) return unawaited(row.shelf!.retry());
    final item = row.items[_remote.column];
    if (item.id != null) {
      onOpen?.call(item);
      return _open(item);
    }

    onOpen?.call(null);
    _SearchOutside.has(row.shelf!) ? _app.showAllOutside(session, row, resume) : _app.wholeRow(session, row, resume);
  }

  void _open(BaseItemDto item) {
    if (!item.isTvChannel) return _app.title(session, item, resume);
    _LivePage(_app.open('live-tv', resume), session, fromCard: true).tune(item);
  }

  void hold() {
    if (_isLit() && selected != null) _app.itemMenu(session, selected!, resume);
  }

  void control(ControlRequest request) {
    if (!request.isPlay || !_isLit() || _page.bar?.focused == true) return;
    final item = selected;
    if (item == null) return;
    item.isTvChannel ? _open(item) : _app.playCard(session, item, resume);
  }
}
