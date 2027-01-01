part of 'pages.dart';

/// Where someone can go in a book, in steps from its beginning to its end.
typedef _BookPlaces = ({int count, int current, String Function(int) describe, Future<void> Function(int) choose});

typedef _ReaderAction = ({String icon, String label, Action run});

enum _ReaderFocus { page, buttons, bar }

/// What reading a text and reading a comic have in common: turning pages with the remote, the buttons that come up over
/// the page, and what follows the last page. ReaderFrame in the client.
abstract class _Reader {
  _Reader(this.app, this.session, this.item, this.back);

  final App app;
  final Session session;
  final BaseItemDto item;
  final Action back;

  late Page page;

  /// What is read. The buttons are over it.
  late final web.HTMLElement stage;
  late final web.HTMLElement _over, _detail, _bar, _filled, _mark, _label, _row;
  List<web.HTMLElement> _buttons = [];
  _ReaderFocus _focus = _ReaderFocus.page;
  int _button = 0;

  /// The place under the mark on the line. Null until it is moved.
  int? _target;

  /// Steps one press takes along the line, by how long the key has been held.
  final _strides = Strides(const [1, 2, 5, 10]);

  ReadingReport get report;

  /// Whether the book is read from right to left.
  bool get isMirrored;

  /// Whether up and down go through the book as well.
  bool get isVertical => false;

  /// Where in the book the page is.
  String get detail;
  _BookPlaces get places;
  List<_ReaderAction> get actions;

  /// Shows the first page, and hears from then on what changes.
  void begin();
  void end();

  /// Goes on with 1 and back with -1. Returns false where the book ends.
  Future<bool> turn(int direction, {required bool isHeld});

  /// Sees every press on the page first. Returns whether it used it.
  bool handle(Key key) => false;

  /// What holding OK down on the page does.
  Action? get closer => null;

  /// Whether Back ends something on the page first, which [handle] does.
  bool get isBusy => false;

  void open(Page page) {
    this.page = page;
    stage = add(page.root, 'stage');
    _over = add(page.root, 'book-over')..concealed = true;
    final head = add(_over, 'book-head');
    final words = add(head, 'book-words');
    add(words, 'type-heading', item.name);
    _detail = add(words, 'type-small');
    add(head, 'unnoted glyph visibilityOff').concealed = !session.isUnnoted.value;
    final controls = add(_over, 'book-controls');
    _bar = add(controls, 'place-bar');
    _filled = add(add(_bar, 'place-rail'), 'filled');
    _mark = add(_bar, 'place-mark');
    _label = add(_bar, 'place-label type-label');
    _row = add(controls, 'actions');
    final stopReading = app.saver.idle.leaveTime(readingLimit);
    page
      ..press = _press
      ..hold = closer
      ..isBegun = (() => isBusy || _focus != _ReaderFocus.page)
      ..onChannel = ((direction) => _turnByKey(-direction))
      ..control = _control
      ..hasOwnKeys = true
      ..leave = () {
        stopReading();
        end();
        _endSlide();
        _onGone?.call();
        unawaited(report.close());
      };
    begin();
  }

  void show() {
    _focus = _ReaderFocus.buttons;
    _button = 0;
    draw();
  }

  void hide() {
    _focus = _ReaderFocus.page;
    _target = null;
    draw();
  }

  void draw() {
    final hasControls = _focus != _ReaderFocus.page;
    _over.concealed = !hasControls;
    if (!hasControls) return page.select(stage);
    _write(_detail, detail);
    _drawBar();
    _drawButtons();
    page.select(_focus == _ReaderFocus.bar ? _bar : _buttons[_button]);
  }

  web.HTMLElement? _sheet;
  Action? _onGone;
  Action _endSlide = () {};

  /// 1 when the next page comes after this one and -1 when it comes before it. Null when it does not follow from it.
  int? step;

  /// Shows [sheet] in the place of what was read, which goes out on the other side: PageTurner in the client. [onGone]
  /// hears once that has happened to this one.
  void replace(web.HTMLElement sheet, {Action? onGone}) {
    _endSlide();
    final (last, clear, step) = (_sheet, _onGone, this.step);
    stage.insertBefore(sheet, last?.nextSibling);
    _sheet = sheet;
    _onGone = onGone;
    if (last == null) return;

    Timer? slide;
    void finish() {
      slide?.cancel();
      stage.classList.remove('turning');
      last.remove();
      clear?.call();
      _endSlide = () {};
    }

    if (step == null) return finish();
    final axis = isVertical ? 'Y' : 'X';
    final side = isMirrored && !isVertical ? -step : step;
    last.classList.add('gone');
    sheet.style.transform = 'translate$axis(${side * 100}%)';
    // It begins there.
    sheet.getBoundingClientRect();
    stage.classList.add('turning');
    sheet.style.transform = '';
    last.style.transform = 'translate$axis(${-side * 100}%)';
    slide = Timer(delay('scrollDuration'), finish);
    _endSlide = finish;
  }

  void _drawBar() {
    final (:count, :current, :describe, choose: _) = places;
    double share(int place) => count < 2 ? 0 : place / (count - 1);
    final target = _target ?? current;
    final at = 100 * (isMirrored ? 1 - share(target) : share(target));
    _bar.classList.toggle('mirrored', isMirrored);
    _filled.style.transform = 'scaleX(${share(current)})';
    for (final element in [_mark, _label]) {
      element.style
        ..left = '$at%'
        ..transform = 'translateX(-$at%)';
    }
    _write(_label, describe(target));
  }

  void _drawButtons() {
    final looks = [for (final (:icon, :label, run: _) in actions) '$icon $label'].join('\n');
    if (_row.getAttribute('data-look') == looks) return;
    _row
      ..setAttribute('data-look', looks)
      ..textContent = '';
    _buttons = [for (final (:icon, :label, run: _) in actions) _signed(_row, 'button', icon, label)];
  }

  void _press(Key key) {
    if (_focus != _ReaderFocus.page) return _pressControls(key);
    if (handle(key)) return;
    switch (key) {
      case Key.back:
        back();
      case Key.left || Key.right:
        _turnByKey((key == Key.right) == isMirrored ? -1 : 1);
      case Key.up || Key.down when isVertical:
        _turnByKey(key == Key.up ? -1 : 1);
      case Key.ok || Key.up || Key.down:
        if (!app.isKeyHeld) show();
    }
  }

  void _pressControls(Key key) {
    final isOnBar = _focus == _ReaderFocus.bar;
    switch (key) {
      case Key.back:
        return hide();
      case Key.up when isOnBar:
        return app.isKeyHeld ? null : hide();
      case Key.up:
        _focus = _ReaderFocus.bar;
      case Key.down when isOnBar:
        _focus = _ReaderFocus.buttons;
        _target = null;
      case Key.ok when isOnBar:
        final (count: _, :current, describe: _, :choose) = places;
        final target = _target ?? current;
        hide();
        unawaited(choose(target));
        return;
      case Key.ok:
        return actions[_button].run();
      case Key.left || Key.right when isOnBar:
        final (:count, :current, describe: _, choose: _) = places;
        final step = _strides.take(isRepeat: app.isKeyHeld) * ((key == Key.right) == isMirrored ? -1 : 1);
        _target = ((_target ?? current) + step).clamp(0, count - 1);
      case Key.left || Key.right:
        _button = (_button + (key == Key.left ? -1 : 1)).clamp(0, _buttons.length - 1);
      case Key.down:
        return;
    }
    draw();
  }

  void _control(ControlRequest request) {
    switch (request) {
      case ControlPress(button: ControlButton.next):
        unawaited(_turn(1));
      case ControlPress(button: ControlButton.previous):
        unawaited(_turn(-1));
      case ControlSkip(:final by):
        unawaited(_turn(by.isNegative ? -1 : 1));
      default:
        break;
    }
  }

  void _turnByKey(int direction) => unawaited(_turn(direction, isHeld: app.isKeyHeld));

  Future<void> _turn(int direction, {bool isHeld = false}) async {
    if (_focus != _ReaderFocus.page) return;
    step = isHeld ? null : direction;
    try {
      final hasTurned = await turn(direction, isHeld: isHeld);
      if (!hasTurned && direction > 0 && !isHeld && app.current == page) await _askWhatNext();
    } on Exception catch (error, stack) {
      failTurn(error, stack);
    }
  }

  void failTurn(Exception error, StackTrace stack) {
    app.platform.log.error('Could not go to another page', error, stack);
    if (page.active) app.toasts.show(t('page_failed'), icon: 'error', subject: 'page');
  }

  Future<void> _askWhatNext() async {
    final found = await _hold(page, () async {
      try {
        return (next: await session.books.getNext(item));
      } on Exception catch (error, stack) {
        app.platform.log.error('Could not find the next book', error, stack);
        return (next: null);
      }
    });
    if (found == null || !page.active) return;
    final next = found.next;
    _ask(
      page,
      t('book_end'),
      answers: [
        if (next != null) (t('read_next', {'title': next.name ?? ''}), () => app.read(session, next, back)),
        (t('close_book'), back),
      ],
    );
  }
}

/// How somebody likes their pages, beside the page that changes with it.
class _ReaderSettings extends _Ticks {
  _ReaderSettings(super.source, this._title, this._list);

  final String _title;
  final List<_Option> Function(_ReaderSettings) _list;

  void settle({int focus = 0}) => ask(_title, _list(this), focus: focus);

  _Option flag(String name, Setting<bool> setting) => _option(name, () {
    setting.value = !setting.value;
    settle(focus: at);
  }, isOn: setting.value);

  /// Somebody who has never chosen has the [initial] one.
  _Option choice<T extends Object>(
    String name,
    Setting<T?> setting,
    List<T> values,
    String Function(T) describe, {
    T? initial,
  }) => _option(
    name,
    () {
      final row = at;
      void goBack() => settle(focus: row);
      final chosen = values.indexOf((setting.value ?? initial)!);
      ask(
        name,
        [
          for (final value in values)
            _option(describe(value), () {
              setting.value = value;
              goBack();
            }),
        ],
        chosen: {chosen},
        focus: chosen,
        onBack: goBack,
      );
    },
    chosen: describe((setting.value ?? initial)!),
    leadsOn: true,
  );
}
