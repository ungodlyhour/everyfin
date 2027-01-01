part of 'pages.dart';

typedef _Stop = ({web.HTMLElement element, Action choose});

/// A page with a few things to choose, of which an arrow finds the nearest: StepPage in the client. All of it moves up
/// where it is higher than the screen.
abstract class _CareForm {
  _CareForm(this.app, this.session, this.visit, this.back, {this.exit, this.over});

  final App app;
  final Session session;
  final CareVisit visit;
  final Action back;

  /// Leads out of looking after somebody, where that is not the way back.
  final Action? exit;

  /// The page that this lies over, if it does not take its place.
  Page? over;

  late Page page;
  late web.HTMLElement _sheet;
  late _CarePlaces places;
  final _stops = <String, _Stop>{};
  String at = '1';

  /// The way back along the last arrows, which is the one that somebody expects.
  final _trail = <({String from, Key key})>[];
  Timer? _minute;

  void build(web.HTMLElement row);
  void drawAll();

  void show() {
    void close() {
      _minute?.cancel();
      places.remove();
    }

    final here = page = over == null ? app.open('care', back) : _overlay(over!, 'care covering', onClose: close);
    final Page(:leave, :onShow) = here;
    here.resume = switch (over) {
      final below? => _resumeOver(below, (page) {
        over = page;
        show();
      }),
      null => show,
    };
    _corner(here, session);
    _sheet = add(here.root, 'care-sheet');
    build(add(_sheet, 'care-row'));
    here
      ..press = _press
      ..whenBrowsing = _light
      ..onShow = () {
        onShow?.call();
        unawaited(_check());
      }
      ..leave = () {
        close();
        leave();
      };
    if (!visit.isMine) _minute = Timer.periodic(programmeTick, (_) => _check());
    draw();
  }

  void draw() {
    if (!page.root.isConnected) return;
    final place = _stops.keys.toList().indexOf(at);
    _stops.clear();
    drawAll();
    if (!_stops.containsKey(at)) {
      at = _stops.keys.elementAt(place.clamp(0, _stops.length - 1));
      _trail.clear();
    }
    _light();
  }

  void stop(String name, web.HTMLElement element, Action choose) => _stops[name] = (element: element, choose: choose);

  void stopAtPlaces(void Function(int number) choose) {
    for (final (index, box) in places.boxes.indexed) {
      stop('${index + 1}', box, () => choose(index + 1));
    }
  }

  web.HTMLElement button(web.Element parent, String name, String label, Action choose, {String? icon}) {
    final root = add(parent, 'broad type-label');
    if (icon != null) add(root, 'glyph $icon');
    add(root, 'word', label);
    stop(name, root, choose);
    return root;
  }

  void _light() {
    final element = _stops[at]!.element;
    page.select(element);
    final hidden = _sheet.offsetHeight - page.root.clientHeight;
    var top = element.offsetHeight ~/ 2;
    for (
      web.HTMLElement? part = element;
      part != null && part != _sheet;
      part = part.offsetParent as web.HTMLElement?
    ) {
      top += part.offsetTop;
    }
    _sheet.style.transform = 'translateY(-${hidden > 0 ? (top - page.root.clientHeight ~/ 2).clamp(0, hidden) : 0}px)';
  }

  void _press(Key key) {
    if (key == Key.back) return page.back();
    if (key == Key.ok) return _stops[at]!.choose();
    final next = _back(key) ?? _nearest(key);
    if (next == null) return key == Key.up ? page.upToMusic() : null;
    at = next;
    _light();
  }

  String? _back(Key key) {
    final last = _trail.lastOrNull;
    if (last == null || last.key != _opposites[key] || !_stops.containsKey(last.from)) return null;
    return _trail.removeLast().from;
  }

  static const _opposites = {Key.up: Key.down, Key.down: Key.up, Key.left: Key.right, Key.right: Key.left};

  /// What lies beside this one comes first, and what is only somewhere in that direction after it.
  String? _nearest(Key key) {
    final isAcross = key == Key.left || key == Key.right;
    final isOn = key == Key.right || key == Key.down;
    ({double start, double end, double near, double far}) measure(web.HTMLElement element) {
      final box = element.getBoundingClientRect();
      return isAcross
          ? (start: box.left, end: box.right, near: box.top, far: box.bottom)
          : (start: box.top, end: box.bottom, near: box.left, far: box.right);
    }

    final here = measure(_stops[at]!.element);
    String? found;
    var least = double.infinity;
    for (final MapEntry(key: name, value: stop) in _stops.entries) {
      final there = measure(stop.element);
      final way = isOn ? there.start - here.end : here.start - there.end;
      if (name == at || way < 0) continue;
      final aside = ((there.near + there.far) - (here.near + here.far)).abs() / 2;
      final isBeside = there.near < here.far && there.far > here.near;
      final cost = isBeside ? way * _far + aside : _far * _far + aside;
      if (cost < least) (found, least) = (name, cost);
    }
    if (found == null) return null;
    if (_trail.lastOrNull?.key != key) _trail.clear();
    _trail.add((from: at, key: key));
    return found;
  }

  /// More than the longest way on a screen.
  static const _far = 100000.0;

  void say(String text) => _notice(app.current!, text);

  void leave() {
    (exit ?? page.back)();
    say(t('care_gone'));
  }

  /// Somebody else may no longer want this helper.
  Future<void> _check() async {
    final here = page;
    bool isInFront() => here.active && !session.hidden;
    if (isInFront() && await visit.isOver() && isInFront()) leave();
  }

  /// Tells what became of a change, and has the page show it.
  Future<CareAnswer?> ask(Future<CareAnswer?> change, {BaseItemDto? title}) async {
    final here = page;
    try {
      final answer = await change;
      if (!here.root.isConnected || answer == null) return null;
      if (answer == CareAnswer.lost) {
        leave();
        return null;
      }
      draw();
      if (describeCare(answer, visit, title: title) case final words?) say(words);
      return answer;
    } on Exception catch (error) {
      if (here.root.isConnected) say(_explain(error));
      return null;
    }
  }
}

/// All there is to somebody's home page: CarePage in the client.
class _CareOverview extends _CareForm {
  _CareOverview(super.app, super.session, super.visit, super.back);

  late web.HTMLElement _side;
  SimplePage get _shown => visit.page;
  SimpleHome get _home => visit.care.home;
  Map<String, String> get _names => visit.person.names;

  @override
  void build(web.HTMLElement row) {
    final main = add(row, 'care-most');
    add(main, 'type-display', t('care_page', _names));
    add(main, 'care-hint type-body', t('care_tap'));
    places = _CarePlaces(main, session);
    add(main, 'care-hint type-body', t('care_privacy', _names));
    _side = add(row, 'care-side');
  }

  @override
  void drawAll() {
    places.draw(_shown);
    stopAtPlaces(_choose);
    _side.textContent = '';
    if (visit.retry case final retry?) {
      button(_side, 'retry', t('try_again'), () => unawaited(ask(visit.change(retry))));
    }
    button(_side, 'put', t('care_somewhere'), _put, icon: 'add');
    button(_side, 'play', t('care_play'), _play, icon: 'liveTv');
    add(_side, 'type-heading', visit.person.name);
    final rows = add(_side, 'care-rows');
    _row(rows, 'on', t('care_simple'), t('care_six'), () => unawaited(ask(visit.setOn())), isOn: _shown.on);
    _row(rows, 'subtitles', t('subtitles'), describeHomeSubtitles(_shown.subtitles), _subtitles);
    if (!visit.care.isAdministrator) return;
    final helpers = visit.helpers.map((person) => person.name).join(', ');
    _row(rows, 'helpers', t('care_helpers'), helpers.isEmpty ? t('care_nobody') : helpers, _helpers);
  }

  void _row(web.Element parent, String name, String label, String detail, Action choose, {bool? isOn}) {
    final row = add(parent, 'care-choice');
    final words = add(row, 'care-words');
    add(words, 'type-heading', label);
    add(words, 'care-hint type-body', detail);
    if (isOn != null) {
      add(row, isOn ? 'flag on' : 'flag');
    } else {
      add(row, 'glyph chevron');
    }
    stop(name, row, choose);
  }

  void _choose(int number) {
    final place = _shown.place(number);
    _Drawer(page).ask(placeName(place, helper: true), [
      _option(t('care_somewhere'), () => _put(number: number), icon: 'add'),
      _option(t('care_carry'), () => unawaited(ask(visit.change(() => _home.carryOn(_shown, number)))), icon: 'play'),
      if (!place.isEmpty)
        _option(
          t('care_empty_it'),
          () => unawaited(ask(visit.change(() => _home.clear(_shown, number)))),
          icon: 'close',
        ),
    ]);
  }

  void _put({int? number}) {
    if (!visit.isOffered) return leave();
    void open(BaseItemDto title) => _CarePut(
      app,
      session,
      CareVisit(visit.care, visit.person, _shown),
      show,
      exit: back,
      title: title,
      number: number,
      onChange: visit.show,
    ).show();
    unawaited(app.pickTitle(session, t('care_somewhere'), show, open));
  }

  void _play() {
    if (!visit.isOffered) return leave();
    void start(BaseItemDto title) {
      show();
      unawaited(ask(visit.play(title), title: title));
    }

    unawaited(app.pickTitle(session, t('care_play'), show, start));
  }

  void _subtitles() => _Drawer(page).ask(
    t('subtitles'),
    [
      for (final setting in SimpleSubtitles.values)
        _option(
          describeHomeSubtitles(setting),
          () => unawaited(ask(visit.change(() => _home.setSubtitles(_shown, setting)))),
        ),
    ],
    chosen: {_shown.subtitles.index},
    focus: _shown.subtitles.index,
  );

  void _helpers() {
    final drawer = _Ticks(page);
    void draw(int focus) {
      final people = visit.candidates.toList();
      drawer.ask(
        t('care_helpers'),
        [
          for (final (index, person) in people.indexed)
            _option(person.name, () async {
              await ask(visit.toggleHelper(person.id));
              if (drawer.page.active) draw(index);
            }),
        ],
        chosen: {
          for (final (index, person) in people.indexed)
            if (visit.person.helpers.contains(person.id)) index,
        },
        focus: focus,
      );
    }

    draw(0);
  }
}

/// Where a title is to go, with a few words of the helper: the other half of CarePage in the client.
class _CarePut extends _CareForm {
  _CarePut(
    super.app,
    super.session,
    super.visit,
    super.back, {
    super.exit,
    super.over,
    required this.title,
    this.number,
    this.onChange,
  }) {
    at = '${number ?? 1}';
  }

  final BaseItemDto title;
  final void Function(SimplePage)? onChange;
  int? number;
  String words = '';
  late web.HTMLElement _room, _buttons;

  @override
  void build(web.HTMLElement row) {
    final about = add(row, 'care-side care-title');
    _carePicture(add(about, 'care-cover'), session, title);
    add(about, 'type-title', title.name ?? '');
    add(about, 'care-hint type-body', visit.isMine ? t('care_mine') : t('care_this', visit.person.names));
    final main = add(row, 'care-most care-where');
    add(main, 'type-title', t('care_where'));
    places = _CarePlaces(main, session);
    _room = add(main, 'care-hint type-body');
    _buttons = add(main, 'care-buttons');
  }

  @override
  void drawAll() {
    places.draw(visit.page, chosen: number, title: title);
    stopAtPlaces((chosen) {
      number = chosen;
      draw();
    });
    final old = number == null ? null : visit.page.place(number!);
    final makesRoom = old != null && old.makesRoomFor(title);
    _room
      ..concealed = !makesRoom
      ..textContent = makesRoom ? t('care_replace', {'title': placeName(old, helper: true)}) : '';
    _buttons.textContent = '';
    if (!visit.isMine) button(_buttons, 'words', words.isEmpty ? t('care_words') : words, _write);
    button(_buttons, 'save', visit.isMine ? t('care_put_mine') : t('care_put', visit.person.names), _save);
  }

  Future<void> _write() async {
    final text = await _enterText(page, t('care_words'), initial: words);
    if (text == null) return;
    words = text.trim();
    draw();
  }

  void _save() {
    final chosen = number;
    if (chosen == null) return say(t('care_choose'));
    if (words.runes.length > CareVisit.mostLetters) return say(t('care_limit'));
    unawaited(_put(chosen));
  }

  Future<void> _put(int number) async {
    final here = page;
    final answer = await ask(visit.put(number, title, words: words), title: title);
    if (answer != CareAnswer.saved && answer != CareAnswer.changed) return;
    onChange?.call(visit.page);
    if (answer == CareAnswer.changed || !here.active) return;
    page.back();
    say(describeCare(CareAnswer.saved, visit, title: title)!);
  }
}
