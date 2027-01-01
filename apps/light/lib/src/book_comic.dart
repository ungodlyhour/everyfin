part of 'pages.dart';

/// A page of a comic, as far as it has come.
class _Leaf {
  _BookPicture? picture;
  PictureProblem? problem;

  /// What is on its way, for whoever turns to it before it has come.
  Future<PictureProblem?>? coming;
}

/// Shows a comic page by page: ComicReader in the client.
class _ComicReader extends _Reader {
  _ComicReader(super.app, super.session, super.item, super.back, this._reading);

  /// How much larger a page is unpacked to look at it closely.
  static const _closer = 2;

  final ComicReading _reading;

  /// Pages one press passes, by how long the key has been held.
  final _passing = Strides(const [1, 2, 5]);
  late final _direction = _preferences.directionOf(
    item,
    initial: _comic.isRightToLeft ? ReadingDirection.rightToLeft : ReadingDirection.leftToRight,
  );
  late final List<Action> _stops;
  final _leaves = <(int, _PictureBox), _Leaf>{};
  final _closeUps = <int, _BookPicture>{};
  late web.HTMLElement _spread;
  List<web.HTMLElement> _slots = [];

  /// What is on the sheet: which pages, and for how much of the screen.
  (List<int>, _PictureBox)? _shown;
  late final _number = add(stage, 'comic-number type-display')..concealed = true;
  late final _hint = add(stage, 'zoom-hint type-small', t('zoom_hint'))..concealed = true;
  PictureZoom? _zoom;

  /// Whether the page was read up to, and not just looked at from further away.
  bool _isReadUpTo = false;

  /// The page someone has got to while the key is held. Nothing loads until it is let go.
  int? _rushTo;
  Timer? _rest, _retry;
  int _attempt = 0, _closeAttempt = 0;

  Comic get _comic => _reading.comic;
  BookPreferences get _preferences => session.books.preferences;
  ComicPlace get _place => _reading.place.value!;

  /// What a page has to fit into, in pixels.
  _PictureBox get _box => switch (_place.width) {
    null => (width: pixels(widthOf('canvas')), height: pixels(heightOf('canvas'))),
    final width => (width: (pixels(widthOf('canvas')) * width).round(), height: null),
  };

  @override
  late final report = session.books.report(item, isFinished: () => _isReadUpTo && _reading.isAtEnd);

  @override
  bool get isMirrored => _direction.value == ReadingDirection.rightToLeft;

  /// Whether the page is gone down bit by bit.
  @override
  bool get isVertical => _place.width != null;

  @override
  String get detail => _describe(_place.pages.last);

  @override
  _BookPlaces get places =>
      (count: _reading.pageCount, current: _place.pages.last, describe: _describe, choose: (page) async => _jump(page));

  String _describe(int page) => describeComicPlace(page, _reading.pageCount);

  @override
  List<_ReaderAction> get actions => [
    (icon: 'book', label: t('comic_view'), run: _chooseView),
    if (!isVertical)
      (
        icon: 'zoomIn',
        label: t('zoom'),
        run: () {
          hide();
          _goCloser();
        },
      ),
  ];

  @override
  void begin() {
    _stops = [
      _reading.place.listen((_) => _onPlace()),
      _preferences.comicView.listen((_) {
        step = null;
        unawaited(_reading.setView(_preferences.comicViewOn(hasTwoPages: false)));
      }),
      _direction.listen((_) {
        step = null;
        _drawSheet();
        draw();
      }),
    ];
    _onPlace();
  }

  @override
  void end() {
    _attempt++;
    for (final stop in _stops) {
      stop();
    }
    _rest?.cancel();
    _retry?.cancel();
    _keepOnly(const {});
    _dropCloseUps();
  }

  void _onPlace() {
    report.moveTo(pageTicks(_place.page));
    _zoomOut();
    final (pages, box) = (_place.pages, _box);
    // On the way down a long page nothing new is needed.
    if (_shown case (final shown, final before) when before == box && shown.join(' ') == pages.join(' ')) {
      _slide();
    } else {
      _shown = (pages, box);
      _drawSheet();
      unawaited(_load());
    }
    draw();
  }

  /// Loads the pages on screen, then the ones someone may turn to next.
  Future<void> _load() async {
    final attempt = ++_attempt;
    _retry?.cancel();
    final (pages, box) = (_place.pages, _box);
    final problems = await Future.wait([for (final page in pages) _bring(page, box)]);
    if (attempt != _attempt) return;

    if (problems.contains(PictureProblem.serverAway)) {
      // From the start, because it is not known yet how large the page is.
      _retry = Timer(retryDelay, () => unawaited(_openAnew()));
    }
    final ahead = _reading.view == ComicView.spread ? 2 : 1;
    final beside = [
      for (var step = 1; step <= ahead; step++) ...[pages.last + step, pages.first - step],
    ].where((page) => page >= 0 && page < _reading.pageCount);
    _keepOnly({for (final page in pages.followedBy(beside)) (page, box)});
    for (final page in beside) {
      await _bring(page, box);
      if (attempt != _attempt) return;
    }
  }

  Future<void> _openAnew() {
    step = null;
    _shown = null;
    return _reading.open(_place.page);
  }

  void _keepOnly(Set<(int, _PictureBox)> wanted) {
    final others = {..._leaves.keys}.difference(wanted);
    for (final key in others) {
      _leaves.remove(key)?.picture?.letGo();
    }
  }

  /// Returns what went wrong, or null when it is there.
  Future<PictureProblem?> _bring(int page, _PictureBox box) async {
    final leaf = _leaves[(page, box)] ??= _Leaf();
    if (leaf.picture != null) return null;
    return leaf.coming ??= _fetch(leaf, page, box).whenComplete(() => leaf.coming = null);
  }

  Future<PictureProblem?> _fetch(_Leaf leaf, int page, _PictureBox box) async {
    final (:picture, :problem) = await _unpack(page, box);
    if (_leaves[(page, box)] != leaf) {
      picture?.letGo();
      return null;
    }

    leaf
      ..picture = picture
      ..problem = problem;
    if (_shown case (final pages, final shown) when shown == box && pages.contains(page)) _fill(pages.indexOf(page));
    return problem;
  }

  Future<({_BookPicture? picture, PictureProblem? problem})> _unpack(int page, _PictureBox box) async {
    try {
      final picture = await _BookPicture.unpack(await _comic.getPage(page), box);
      return (picture: picture..standOn(PageColours.dark), problem: null);
    } on Object catch (error, stack) {
      app.platform.log.error('Could not show a page of a comic', error, stack);
      return (picture: null, problem: error is ServerUnreachable ? PictureProblem.serverAway : PictureProblem.broken);
    }
  }

  /// Puts new places for the pages into the place of those that were there.
  void _drawSheet() {
    final sheet = web.document.createElement('div') as web.HTMLElement
      ..className = isVertical ? 'comic-sheet long' : 'comic-sheet'
      ..dir = isMirrored ? 'rtl' : 'ltr';
    _slots = [for (final _ in _place.pages) add(sheet, 'comic-slot')];
    _spread = sheet;
    for (var i = 0; i < _slots.length; i++) {
      _fill(i);
    }
    replace(sheet);
  }

  void _fill(int index) {
    final slot = _slots[index];
    final leaf = _leaves[(_place.pages[index], _box)];
    slot.textContent = '';
    if (leaf?.picture case final picture?) {
      _lay(picture, slot);
      _slide();
    } else if (leaf?.problem case final problem?) {
      add(slot, 'glyph photo');
      add(slot, 'type-body', problem == PictureProblem.broken ? t('comic_page_broken') : t('error_server_unreachable'));
    } else {
      waiting(slot).classList.add('large');
    }
  }

  /// Two pages meet in the middle, as in print.
  void _lay(_BookPicture picture, web.HTMLElement slot) {
    final (:width, :height) = _sizeOf(picture);
    picture.element.style
      ..width = '${width}px'
      ..height = '${height}px';
    slot.appendChild(picture.element);
  }

  /// In units of the screen.
  ({double width, double height}) _sizeOf(_BookPicture picture) {
    final (:width, :height) = picture.size;
    final (wide, high) = (widthOf('canvas'), heightOf('canvas'));
    final share = switch (_place.width) {
      null => min(wide / _slots.length / width, high / height),
      final part => wide * part / width,
    };
    return (width: width * share, height: height * share);
  }

  /// Goes along a page that is longer than the screen, whose middle is in the middle by itself.
  void _slide() {
    final picture = _leaves[(_place.page, _box)]?.picture;
    if (!isVertical || picture == null) return;
    final over = max(0, _sizeOf(picture).height - heightOf('canvas'));
    picture.element.style.transform = 'translateY(${(0.5 - _place.top) * over}px)';
  }

  @override
  Future<bool> turn(int direction, {required bool isHeld}) async {
    if (_rushTo != null || isHeld && !isVertical) {
      _rush(direction);
      return true;
    }

    _isReadUpTo = true;
    return _reading.turn(direction);
  }

  /// Shows only the numbers, until the key is let go.
  void _rush(int direction) {
    final page = (_rushTo ?? _place.page) + direction * _passing.take(isRepeat: true);
    _rushTo = page.clamp(0, _reading.pageCount - 1);
    _write(_number, _describe(_rushTo!));
    _number.concealed = false;
    _spread.concealed = true;
    _rest?.cancel();
    _rest = Timer(delay('restDelay'), () {
      final page = _rushTo!;
      _rushTo = null;
      _number.concealed = true;
      _spread.concealed = false;
      _passing.rest();
      _jump(page);
    });
  }

  void _jump(int page) {
    step = null;
    _isReadUpTo = false;
    unawaited(_reading.open(page, isPaired: true));
  }

  void _chooseView() => _ReaderSettings(
    page,
    t('comic_view'),
    (settings) => [
      settings.choice(
        t('comic_pages'),
        _preferences.comicView,
        ComicView.values,
        describeComicView,
        initial: _preferences.comicViewOn(hasTwoPages: false),
      ),
      settings.choice(t('reading_direction'), _direction, ReadingDirection.values, describeReadingDirection),
    ],
  ).settle();

  @override
  bool get isBusy => _zoom?.isClose ?? false;

  @override
  Action get closer => _goCloser;

  @override
  bool handle(Key key) {
    final zoom = _zoom;
    if (zoom == null || !zoom.isClose) return false;
    switch (key) {
      case Key.back:
        _zoomOut();
      case Key.ok:
        _goCloser();
      case Key.left:
        _look(zoom.move(right: -1));
      case Key.right:
        _look(zoom.move(right: 1));
      case Key.up:
        _look(zoom.move(down: -1));
      case Key.down:
        _look(zoom.move(down: 1));
    }
    return true;
  }

  /// Starts where reading the page starts.
  void _goCloser() {
    final pages = [for (final page in _place.pages) ?_leaves[(page, _box)]?.picture?.size];
    if (isVertical || _rushTo != null || pages.length != _place.pages.length) return;

    final zoom =
        _zoom ??
        PictureZoom(
          // Pages of different sizes are shown equally high.
          pictureWidth: pages.fold(0, (sum, size) => sum + size.width / size.height),
          pictureHeight: 1,
          screenWidth: widthOf('canvas').toDouble(),
          screenHeight: heightOf('canvas').toDouble(),
        );
    final next = zoom.closer(x: isMirrored ? 1 : -1, y: -1);
    if (!next.isClose) return _zoomOut();
    _look(next);
    if (_closeUps.isEmpty) unawaited(_bringCloseUps());
  }

  void _look(PictureZoom? zoom) {
    _zoom = zoom;
    final isClose = zoom?.isClose ?? false;
    _hint.concealed = !isClose;
    _spread.style.transform = isClose
        ? 'translate(${zoom!.offset.x * 100}%, ${zoom.offset.y * 100}%) scale(${zoom.scale})'
        : '';
  }

  void _zoomOut() {
    _dropCloseUps();
    if (_zoom != null) _look(null);
  }

  void _dropCloseUps() {
    _closeAttempt++;
    for (final picture in _closeUps.values) {
      picture.letGo();
    }
    _closeUps.clear();
  }

  /// With more detail, over the pages themselves.
  Future<void> _bringCloseUps() async {
    final attempt = ++_closeAttempt;
    final (width: wide, height: high) = _box;
    for (final (index, page) in _place.pages.indexed) {
      final (:picture, problem: _) = await _unpack(page, (width: wide * _closer, height: high! * _closer));
      if (picture == null) continue;
      if (attempt != _closeAttempt) return picture.letGo();
      _closeUps[page] = picture;
      _slots[index].firstElementChild!.appendChild(picture.element);
    }
  }
}
