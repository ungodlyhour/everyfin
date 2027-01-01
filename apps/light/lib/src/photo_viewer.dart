part of 'pages.dart';

extension OnePhoto on App {
  /// A picture found on its own, among the others in its folder.
  void photo(Session session, BaseItemDto item, Action back) =>
      _PhotoViewer(this, session, back, first: item, load: () => session.photos.reelAround(item)).open();

  /// All that an album or a folder holds, with what lies further inside.
  void photosIn(Session session, BaseItemDto folder, Action back) => _PhotoViewer(
    this,
    session,
    back,
    load: () => session.photos.reelOf(session.photos.query(parentId: folder.id, isRecursive: true)),
  ).open();

  /// What the camera wrote down about a picture, beside it.
  void photoInfo(Session session, BaseItemDto item) => _PhotoInfo(current!, session, item);
}

/// What lies over the picture.
enum _Over { nothing, caption, buttons }

typedef _PhotoAction = ({String id, String icon, String label, bool isOn, Action run});

/// Pictures one after another over the whole screen, by hand or as a slideshow. A video among them takes a page of its
/// own and gives it back.
class _PhotoViewer {
  _PhotoViewer(
    this.app,
    this.session,
    this.back, {
    required Future<PhotoReel> Function() load,
    this.first,
    this.small,
    bool isRunning = false,
    void Function(int steps)? onMove,
  }) {
    show = PhotoShow(
      load: load,
      first: first,
      isRunning: isRunning,
      photos: session.photos,
      library: session.library,
      player: session.player,
      profile: session.profile,
      logger: app.platform.log,
      restDelay: delay('restDelay'),
      loadPicture: _pictures.load,
      keepOnly: _pictures.keepOnly,
      isInFront: () => _page.active && !session.hidden,
      play: _play,
      onMove: onMove,
    );
    show
      ..revision.listen((_) => _draw())
      ..isRunning.listen((isRunning) {
        _zoom = null;
        isRunning ? _hide() : _caption();
      });
  }

  final App app;
  final Session session;
  final Action back;
  final BaseItemDto? first;

  /// The picture from the list stands in for the first one until that is there.
  final web.HTMLImageElement? small;
  late final PhotoShow show;
  late final _pictures = _PhotoPictures(session);

  /// The one with the pictures, or that of a video among them.
  late Page _page;

  /// Whether the next change of page is part of this.
  bool _isStaying = false;
  Action? _endAwake;

  late web.HTMLElement _stage, _middle, _over, _name, _detail, _number, _row, _hint;
  web.HTMLImageElement? _image;
  final _buttons = <String, web.HTMLElement>{};
  List<_PhotoAction> _actions = [];
  String? _button;
  _Over _shade = _Over.caption;
  Timer? _hiding;
  PictureZoom? _zoom;
  bool get _isClose => _zoom?.isClose ?? false;
  bool get _isLost => show.failure != null && show.item == null;

  void open() {
    _build();
    unawaited(show.find());
  }

  void _build() {
    final page = _page = app.open('photo-page', back);
    _stage = add(page.root, 'stage');
    _middle = add(page.root, 'photo-middle');
    _over = add(page.root, 'photo-over');
    final line = add(_over, 'photo-line');
    final words = add(line, 'photo-words');
    _name = add(words, 'type-heading');
    _detail = add(words, 'type-small');
    _number = add(line, 'type-label');
    _row = add(_over, 'actions');
    _hint = add(page.root, 'zoom-hint type-small', t('zoom_hint'));
    _buttons.clear();
    _image = null;
    if (small case final small? when show.reel == null && small.src != '') _put(small..className = 'whole');
    page
      ..press = _press
      ..repeat = ((key) => _press(key, isRepeat: true))
      ..hold = _closer
      ..control = _control
      ..hasOwnKeys = true
      ..onOther = _wake
      ..leave = () {
        _hiding?.cancel();
        _put(null);
        _left();
      };
    _hideSoon();
    _draw();
  }

  /// Another page than one of ours is there.
  void _left() {
    _rest();
    if (_isStaying) return;
    show.close();
    _pictures.close();
    small?.removeAttribute('src');
  }

  void _change(Action page) {
    _isStaying = true;
    page();
    _isStaying = false;
  }

  void _play(BaseItemDto item, {required Duration from}) {
    if (session.isDirected) return app.othersFor(session).play(_build, (player) => player.play(item, from: from));
    _change(() => _playHere(item, from: from));
  }

  void _playHere(BaseItemDto item, {required Duration from}) {
    final screen = app._screen(session, () {
      session.watched();
      _change(_build);
    })..start((player) => player.play(item, from: from));
    final page = _page = screen.page;
    final leave = page.leave;
    page.leave = () {
      leave();
      _left();
    };
  }

  /// The screensaver may come again.
  void _rest() {
    _endAwake?.call();
    _endAwake = null;
  }

  bool get _isHere => _page.root.className == 'photo-page' && _page.root.isConnected;

  void _draw() {
    if (!_isHere) return;
    final item = show.item;
    if (item?.id != _seen) {
      _seen = item?.id;
      _zoom = null;
    }
    show.isMoving ? _endAwake ??= app.saver.idle.stayAwake() : _rest();
    _drawPicture(item);
    _drawMiddle(item);
    final number = show.reel?.position.value;
    final hasWords = item != null && _shade != _Over.nothing && !_isClose || show.isPassing;
    _over.concealed = !hasWords;
    _hint.concealed = !_isClose || _shade == _Over.nothing;
    if (hasWords) {
      _write(_name, item?.name ?? '');
      _write(_detail, item == null ? '' : describePhoto(item));
      _write(
        _number,
        number == null || show.total < 2
            ? ''
            : t('number_of', {'number': formatNumber(number + 1), 'total': formatNumber(show.total)}),
      );
    }
    final hasButtons = hasWords && _shade == _Over.buttons && item != null;
    _row.concealed = !hasButtons;
    if (hasButtons) {
      _drawButtons(item);
    } else if (!_isLost) {
      _select(_stage);
    }
  }

  String? _seen;

  void _select(web.HTMLElement element) {
    if (_page.active) _page.select(element);
  }

  void _drawPicture(BaseItemDto? item) {
    final picture = item == null || show.isPassing ? null : _pictures[item];
    if (picture != null) {
      if (picture != _image && picture != _coming) unawaited(_bring(picture));
    } else if (_image != small || small == null || item?.id != first?.id || show.problem != null) {
      // Those beside it are there already, so nothing but a picture that is late leaves the screen empty.
      _put(null);
    }
    final zoom = _zoom;
    _stage.style.transform = zoom == null || !zoom.isClose
        ? ''
        : 'translate(${zoom.offset.x * 100}%, ${zoom.offset.y * 100}%) scale(${zoom.scale})';
  }

  web.HTMLImageElement? _coming;

  /// The picture before it stays until this one can be drawn at once.
  Future<void> _bring(web.HTMLImageElement picture) async {
    _coming = picture;
    try {
      await picture.decode().toDart;
    } on Object {
      // The browser draws what there is of it.
    }
    if (_coming != picture || !_isHere) return;
    _put(picture);
  }

  void _put(web.HTMLImageElement? picture) {
    _coming = null;
    if (_image == picture) return;
    if (picture != null) _stage.appendChild(picture);
    _image?.remove();
    _image = picture;
    _pictures.sweep();
    _middle.classList.toggle('over', picture != null);
  }

  void _drawMiddle(BaseItemDto? item) {
    final String look;
    if (_isLost) {
      look = 'lost';
    } else if (show.reel?.items.total == 0) {
      look = 'none';
    } else if (show.problem != null && item != null) {
      look = '${show.problem!.name} ${show.isVideo}';
    } else if (show.isVideo && !show.isPassing) {
      look = 'video';
    } else if (show.isPassing) {
      look = '';
    } else {
      look = 'wait';
    }
    if (_middle.getAttribute('data-look') == look) return;
    _middle.setAttribute('data-look', look);
    _middle.textContent = '';
    switch (look) {
      case '':
        break;
      case 'wait':
        add(_middle, 'photo-wait type-heading', '…');
      case 'video':
        add(_middle, 'photo-play glyph play');
      case 'none':
        add(_middle, 'type-heading', t('library_empty'));
      case 'lost':
        add(_middle, 'type-heading', problem(show.failure!));
        _select(add(_middle, 'button', t('try_again')));
      default:
        add(_middle, 'glyph photo');
        add(
          _middle,
          'type-body',
          show.problem == PictureProblem.broken ? t('photo_broken') : t('error_server_unreachable'),
        );
        if (show.isVideo) add(_middle, 'photo-play glyph play');
    }
  }

  void _drawButtons(BaseItemDto item) {
    final isRunning = show.isRunning.value;
    final isFavorite = show.isFavorite(item);
    final isShuffled = show.reel?.isShuffled ?? false;
    _actions = [
      if (show.canPlay) (id: 'play', icon: 'play', label: t('play'), isOn: false, run: show.playVideo),
      if (show.total > 1)
        (
          id: 'run',
          icon: isRunning ? 'pause' : 'slideshow',
          label: isRunning ? t('pause') : t('slideshow'),
          isOn: false,
          run: _toggleRunning,
        ),
      if (!show.isVideo) (id: 'zoom', icon: 'zoomIn', label: t('zoom'), isOn: false, run: _closer),
      (
        id: 'heart',
        icon: isFavorite ? 'favorite' : 'favoriteBorder',
        label: t('favorite'),
        isOn: isFavorite,
        run: () => unawaited(show.toggleFavorite()),
      ),
      if (show.total > 2)
        (
          id: 'shuffle',
          icon: 'shuffle',
          label: '${t('shuffle')}: ${isShuffled ? t('on') : t('off')}',
          isOn: isShuffled,
          run: show.toggleShuffle,
        ),
      (
        id: 'time',
        icon: 'timer',
        label: plural('seconds', session.photos.preferences.slideSeconds.value),
        isOn: false,
        run: _chooseTime,
      ),
      (id: 'details', icon: 'info', label: t('details'), isOn: false, run: () => app.photoInfo(session, item)),
    ];
    final ids = [for (final action in _actions) action.id];
    if (ids.join() != _buttons.keys.join()) {
      _row.textContent = '';
      _buttons.clear();
      for (final id in ids) {
        _buttons[id] = add(_row, 'button');
      }
    }
    for (final (:id, :icon, :label, :isOn, run: _) in _actions) {
      final button = _buttons[id]!;
      button.classList.toggle('on', isOn);
      if (button.getAttribute('data-look') == '$icon $label') continue;
      button.setAttribute('data-look', '$icon $label');
      button.textContent = '';
      add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
    }
    final button = _buttons[_button] ?? _buttons[_button = ids.first]!;
    final over = button.offsetLeft + button.offsetWidth - _row.clientWidth;
    _row.style.transform = 'translateX(-${max(0, over)}px)';
    _select(button);
  }

  void _caption() {
    if (_shade == _Over.nothing) _shade = _Over.caption;
    _hideSoon();
    _draw();
  }

  void _showButtons() {
    if (show.item == null) return;
    if (_shade != _Over.buttons) _button = null;
    _shade = _Over.buttons;
    _hideSoon();
    _draw();
  }

  void _hide() {
    _hiding?.cancel();
    _shade = _Over.nothing;
    _draw();
  }

  void _hideSoon() {
    _hiding?.cancel();
    _hiding = Timer(delay('controlsTimeout'), () => _page.active && !session.hidden ? _hide() : _hideSoon());
  }

  void _wake() => _shade == _Over.nothing ? null : _hideSoon();

  void _toggleRunning() => show.isRunning.value ? show.pause() : show.run();

  void _move(int direction, {bool isRepeat = false}) {
    switch (show.move(direction, isRepeat: isRepeat)) {
      // Saying which one it is tells why nothing happens.
      case PhotoTurn.atEnd || PhotoTurn.passing:
        _caption();
      case PhotoTurn.waiting || PhotoTurn.turned:
        break;
    }
  }

  /// No finer picture is asked for: four times as many pixels are more than an old TV has room for.
  void _closer() {
    final item = show.item;
    final picture = item == null ? null : _pictures[item];
    if (show.isVideo || show.isPassing || picture == null) return;
    show.pause();
    _zoom =
        (_zoom ??
                PictureZoom(
                  pictureWidth: picture.naturalWidth.toDouble(),
                  pictureHeight: picture.naturalHeight.toDouble(),
                  screenWidth: widthOf('canvas').toDouble(),
                  screenHeight: heightOf('canvas').toDouble(),
                ))
            .closer();
    _shade = _Over.caption;
    _hideSoon();
    _draw();
  }

  void _chooseTime() {
    final setting = session.photos.preferences.slideSeconds;
    final menu = _Options(_overlay(_page, 'photo-menu', onClose: _hideSoon), 'library-options');
    menu
      ..show(t('slideshow_time'), [
        for (final seconds in PhotoPreferences.slideChoices)
          (
            name: plural('seconds', seconds),
            on: seconds == setting.value,
            choose: () {
              menu.page.back();
              setting.value = seconds;
            },
          ),
      ], onBack: menu.page.back)
      ..page.press = menu.press;
  }

  void _press(Key key, {bool isRepeat = false}) {
    if (_isLost) {
      if (key == Key.ok) show.retry();
      if (key == Key.back) back();
      return;
    }
    if (_isClose) return _pressClose(key);
    if (_shade == _Over.buttons) return _pressButtons(key);
    switch (key) {
      case Key.back:
        back();
      case Key.left:
        _move(-1, isRepeat: isRepeat);
      case Key.right:
        _move(1, isRepeat: isRepeat);
      case Key.ok when show.canPlay:
        show.playVideo();
      default:
        _showButtons();
    }
  }

  void _pressClose(Key key) {
    final zoom = _zoom!;
    switch (key) {
      case Key.ok:
        return _closer();
      case Key.back:
        _zoom = null;
      case Key.left:
        _zoom = zoom.move(right: -1);
      case Key.right:
        _zoom = zoom.move(right: 1);
      case Key.up:
        _zoom = zoom.move(down: -1);
      case Key.down:
        _zoom = zoom.move(down: 1);
    }
    _draw();
  }

  void _pressButtons(Key key) {
    _hideSoon();
    switch (key) {
      case Key.up || Key.back:
        _hide();
      case Key.left || Key.right:
        final at = _actions.indexWhere((action) => action.id == _button) + (key == Key.left ? -1 : 1);
        _button = _actions[at.clamp(0, _actions.length - 1)].id;
        _draw();
      case Key.ok:
        _actions.firstWhere((action) => action.id == _button).run();
      case Key.down:
        break;
    }
  }

  void _control(ControlRequest request) {
    if (_isLost || _isClose) return;
    switch (request) {
      case ControlPress(button: ControlButton.next):
        _move(1);
      case ControlPress(button: ControlButton.previous):
        _move(-1);
      case ControlSkip(:final by):
        _move(by.isNegative ? -1 : 1);
      case ControlPress(button: ControlButton.playPause):
        _toggleRunning();
      case ControlPress(button: ControlButton.play) when !show.isRunning.value:
        show.run();
      case ControlPress(button: ControlButton.pause || ControlButton.stop) when show.isRunning.value:
        show.pause();
      default:
        break;
    }
  }
}

class _PhotoInfo {
  _PhotoInfo(Page source, this.session, this.item) {
    page = _overlay(source, 'drawer library-options photo-info', onClose: () => _again?.cancel())..press = _press;
    add(page.root, 'name', item.name);
    _clip = add(page.root, 'photo-facts');
    _ask();
  }

  final Session session;
  final BaseItemDto item;
  late final Page page;
  late final web.HTMLElement _clip;
  late web.HTMLElement _list;
  int _place = 0;
  bool _isLost = false;
  Timer? _again;
  int _attempt = 0;

  void _press(Key key) {
    if (key == Key.ok && _isLost) return _ask();
    if (key == Key.ok || key == Key.back) return page.back();
    final over = max(0, _list.offsetHeight - _clip.clientHeight);
    final step = switch (key) {
      Key.up => -size('photoStep'),
      Key.down => size('photoStep'),
      _ => 0,
    };
    _place = (_place + step).clamp(0, over);
    _list.style.transform = 'translateY(-${_place}px)';
  }

  void _start(String style, [String? text]) {
    _clip.textContent = '';
    _list = add(_clip, style, text);
  }

  void _ask() {
    _isLost = false;
    _start('track', '…');
    unawaited(_load());
  }

  Future<void> _load() async {
    final attempt = ++_attempt;
    _again?.cancel();
    try {
      final photo = await session.library.getItem(item.id!);
      if (!page.active || attempt != _attempt) return;
      _isLost = false;
      _start('track');
      for (final (:label, :value) in listPhotoFacts(photo)) {
        final fact = add(_list, 'photo-fact');
        add(fact, 'type-small', label);
        add(fact, 'type-label', value);
      }
    } on Exception catch (error) {
      if (!page.active || attempt != _attempt) return;
      _isLost = true;
      _start('photo-lost');
      add(_list, 'glyph error');
      add(_list, 'type-heading', problem(error));
      page.select(add(_list, 'button', t('try_again')));
      if (error is ServerUnreachable) _again = Timer(retryDelay, () => page.active ? _load() : null);
    }
  }
}
