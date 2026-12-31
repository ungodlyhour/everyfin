part of 'pages.dart';

extension RequestLists on App {
  /// What this person asked for, and what others did for whoever may see that. It starts with those of [filter].
  void requestLists(Session session, RequestFilter filter, Action back) =>
      _RequestLists(this, session, back, filter).show();
}

/// Requests under each other, with who asked and what became of it.
class _RequestLists {
  _RequestLists(this.app, this.session, this.back, this._filter) {
    _open();
  }

  final App app;
  final Session session;
  final Action back;
  RequestFilter _filter;
  Outside get _outside => session.outside;
  Requests get _requests => _outside.requests;

  /// They stay while someone looks at another, with the highlight of each.
  late List<RequestFilter> _filters;
  final _lists = <RequestFilter, RequestLines>{};

  /// What was done about requests until the lists were last asked for.
  int _acts = 0;

  void _open() {
    _acts = _requests.acts.value;
    _filters = RequestFilter.of(_outside.seerr.person);
    if (!_filters.contains(_filter)) _filter = RequestFilter.own;
    _lists.clear();
    for (final filter in _filters) {
      _lists[filter] = RequestLines(_outside.discover.openList(filter), _requests)..close();
    }
  }

  void _renew() {
    _acts = _requests.acts.value;
    for (final filter in _filters) {
      if (filter != RequestFilter.own) _requests.renewList(_lists[filter]!.list, filter);
    }
  }

  void show({bool isPreview = false}) {
    if (_acts != _requests.acts.value) _renew();
    final isAlone = _filters.length == 1;
    final page = app.open(isAlone ? 'request-list outside' : 'request-list tabbed outside', back);
    avatar(add(page.root, 'corner'), session, session.account);
    add(page.root, 'list-name type-title', t(isAlone ? 'your_requests' : 'requests'));
    final tabs = isAlone ? null : _openTabs(page, isPreview: isPreview);
    final view = _RequestView(this, page, tabs, _lists[_filter]!, _filter);

    void reopen() {
      if (!page.active) {
        page.whenBrowsing = reopen;
        return;
      }
      _open();
      show(isPreview: tabs?.focused ?? false);
    }

    final seerr = _outside.seerr;
    final stops = [
      seerr.moves.listen((_) => reopen()),
      seerr.rights.listen((_) {
        if (RequestFilter.values.any((filter) => _filters.contains(filter) != filter.allows(seerr.person))) reopen();
      }),
      _requests.acts.listen((_) => _renew()),
      _requests.waiting.listen((_) => _tellWaiting(page)),
    ];
    page.leave = () {
      tabs?.dispose();
      for (final stop in stops) {
        stop();
      }
      view.close();
    };
    view.open();
  }

  _Sections _openTabs(Page page, {required bool isPreview}) {
    final tabs = _Sections(page, [for (final filter in _filters) describeFilter(filter)], _filters.indexOf(_filter), (
      index,
      preview,
    ) {
      _filter = _filters[index];
      show(isPreview: preview);
    }, focused: isPreview);
    final at = _filters.indexOf(RequestFilter.waiting);
    if (at >= 0) add(tabs.buttons[at], 'tab-count');
    _tellWaiting(page);
    return tabs;
  }

  void _tellWaiting(Page page) {
    final waiting = _requests.waiting.value;
    page.root.querySelector('.tab-count')?.textContent = waiting > 0 ? formatNumber(waiting) : '';
  }
}

/// One of the lists while it is open.
class _RequestView {
  _RequestView(this.owner, this.page, this.tabs, this.lines, this.filter);

  final _RequestLists owner;
  final Page page;
  final _Sections? tabs;
  final RequestLines lines;
  final RequestFilter filter;

  PagedList<RequestEntry> get list => lines.list;
  Requests get _requests => owner._requests;
  late final _window = add(page.root, 'request-lines');
  late final _track = add(_window, 'track');
  late final _note = add(page.root, 'empty');
  final _rows = Window<_RequestLine>();
  late final List<Action> _stops;
  Timer? _rest;
  Duration? _pace;

  /// The fastest of what is around the highlight says how soon to ask again.
  late final _turns = _WhileSeen(
    page,
    every: () => _pace ?? requestRefresh,
    onTurn: () => _pace == null || filter == RequestFilter.own ? null : _requests.renewList(list, filter),
    onSight: _watch,
  );

  void open() {
    _stops = [list.revision.listen((_) => _follow()), _requests.cards.revision.listen((_) => _tell())];
    final minutes = Timer.periodic(const Duration(minutes: 1), (_) => _tell());
    _stops.add(minutes.cancel);
    tabs?.enter = _select;
    page
      ..press = _press
      ..hold = _hold
      ..control = _onControl;
    lines.follow();
    _draw();
    _pace = lines.pace;
    _turns.begin();
    _watch();
  }

  void close() {
    _turns.stop();
    _requests.own.watch(this, visible: false);
    _rest?.cancel();
    for (final stop in _stops) {
      stop();
    }
    _rows.clear((row) => row.remove());
    lines.close();
  }

  void _follow() {
    if (!page.active) {
      page.whenBrowsing ??= () {
        page.whenBrowsing = null;
        _follow();
      };
      return;
    }
    lines.follow();
    _draw();
    _keepUp();
  }

  void _keepUp() {
    if (lines.pace == _pace) return;
    _pace = lines.pace;
    _turns.begin();
    _watch();
  }

  /// Their own requests keep up by themselves, and faster while somebody looks at them.
  void _watch() {
    if (filter == RequestFilter.own) _requests.own.watch(this, visible: page.isSeen, pace: _pace);
  }

  void _draw({bool moving = false}) {
    final step = size('requestRow');
    final strip = Strip(count: lines.count, step: step, extent: _window.clientHeight, focus: lines.index);
    _track.style.transform = 'translateY(-${strip.offset}px)';
    _rows.show(strip.kept, (i) => _RequestLine(_track, owner.session, i * step), (row) => row.remove());
    _tell();
    if (tabs?.focused != true) _select();
    _rest?.cancel();
    void load() {
      for (var i = strip.first; i < strip.end; i++) {
        _rows[i].load();
        unawaited(list.ensure(i));
      }
    }

    moving ? _rest = Timer(delay('restDelay'), load) : load();
  }

  void _tell() {
    for (var i = 0; i < lines.count; i++) {
      if (_rows.has(i)) _rows[i].tell(list[i], _requests, filter);
    }
    if (_rest?.isActive != true) {
      for (final row in _rows.values) {
        row.load();
      }
    }
    if (lines.count > 0) {
      _note.textContent = '';
      return;
    }
    _note.textContent = switch (filter) {
      _ when list.failure != null => problem(list.failure!),
      _ when list.total == null => '…',
      RequestFilter.waiting => t('requests_none_waiting'),
      RequestFilter.all => t('library_empty'),
      RequestFilter.own => t('requests_none'),
    };
    if (list.failure != null) add(_note, 'button', t('try_again'));
  }

  void _select() => page.select(
    lines.count > 0 ? _rows[lines.index].root : _note.querySelector('.button') as web.HTMLElement? ?? _note,
  );

  void _press(Key key) {
    if (tabs case final tabs? when tabs.focused) return tabs.press(key);
    switch (key) {
      case Key.back:
        page.back();
      case Key.ok:
        _choose();
      case Key.up when lines.index == 0:
        tabs == null ? page.upToMusic() : tabs!.focus();
      case Key.up || Key.down:
        final next = lines.index + (key == Key.up ? -1 : 1);
        if (next >= lines.count) return;
        lines.highlight(next);
        _draw(moving: true);
        _keepUp();
      case Key.left || Key.right:
        break;
    }
  }

  void _choose() {
    final entry = list[lines.index];
    if (entry == null) return unawaited(list.retry(lines.index));
    final card = lines.cardAt(lines.index)!;
    if (lines.isToDecide(entry)) return _openRequest(page, card, entry, owner.show);
    owner.app.title(owner.session, card, owner.show);
  }

  void _hold() {
    if (tabs?.focused == true) return;
    if (lines.cardAt(lines.index) case final card?) owner.app.itemMenu(owner.session, card, owner.show);
  }

  void _onControl(ControlRequest request) {
    if (tabs?.focused == true) return;
    if (request case ControlPress(button: ControlButton.play || ControlButton.playPause)) {
      if (lines.cardAt(lines.index) case final card?) owner.app.playCard(owner.session, card, owner.show);
    }
  }
}

/// A request in the list. Its words can change without its picture.
class _RequestLine {
  _RequestLine(web.Element track, this.session, int top) : root = add(track, 'card entry request-line') {
    root.style.top = '${top}px';
  }

  final Session session;
  final web.HTMLElement root;
  late final _cover = add(root, 'cover');
  late final _words = add(root, 'entry-text');
  late final _state = add(root, 'request-state');
  String? _told;
  Artwork? _art;
  web.HTMLImageElement? _image;

  void tell(RequestEntry? entry, Requests requests, RequestFilter filter) {
    if (entry == null) return;
    final (:request, report: _) = entry;
    final download = entry.download;
    final now = session.platform.clock.now();
    final card = requests.cards[request.title];
    final standing = requests.standingOf(entry);
    final progress = standing == Standing.loading ? download?.progress : null;
    final words = (
      title: card == null ? null : nameOutside(card),
      detail: describeRequested(requests, request, card),
      state: describeRequest(
        standing,
        coming: describeComing(download, now: now),
        nextDay: requests.nextDayOf(request),
        today: now,
      ),
      asker: describeRequester(request, filter, today: now),
      sign: _iconOf(standing),
      progress: progress,
    );
    _show(card?.poster);
    if (_told == '$words') return;
    _told = '$words';
    _cover.className = 'cover';
    _words.textContent = '';
    words.title == null ? add(_words, 'text-bar') : add(_words, 'type-label', words.title);
    add(_words, 'type-small', words.detail);
    _state.textContent = '';
    final line = add(_state, 'request-standing');
    if (words.sign case final icon?) add(line, 'glyph $icon');
    add(line, 'type-label', words.state);
    if (progress != null) add(add(_state, 'request-progress'), 'done').style.width = '${progress * 100}%';
    add(_state, progress == null ? 'type-small request-asker' : 'type-small', words.asker);
  }

  static String? _iconOf(Standing? standing) => switch (standing) {
    Standing.failed => 'error',
    Standing.there => 'check',
    null => null,
    _ => switch (signFor(standing)) {
      final sign? => signIcon(sign),
      null => null,
    },
  };

  /// Others take the place of a request that goes, or move on for a new one.
  void _show(Artwork? art) {
    if (art == _art) return;
    _art = art;
    _image?.removeAttribute('src');
    _image?.remove();
    _image = null;
  }

  void load() {
    if (_image != null || _art == null) return;
    _image = picture(_cover, _art!, session, pixels(widthOf('requestPicture')), pixels(heightOf('requestPicture')));
  }

  void remove() {
    _image?.removeAttribute('src');
    root.remove();
  }
}
