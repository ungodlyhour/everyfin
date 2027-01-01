part of 'pages.dart';

typedef _Choice = ({String name, bool on, Action choose});

/// Keep the page underneath a side panel. Even a long list of server tags
/// only needs the lines visible in the panel.
class _Options {
  _Options(this.page, this.style);

  final Page page;
  final String style;
  web.HTMLElement? root;
  bool get open => root != null;
  List<_Choice> choices = [];
  final lines = Window<web.HTMLElement>();
  late web.HTMLElement list;
  late int at;
  Action? back;
  late int room;
  Action _giveUp = () {};
  String? Function(int)? detail;
  _Option Function(int)? look;

  void show(
    String title,
    List<_Choice> options, {
    int? focus,
    Action? onBack,
    String? Function(int)? detail,
    _Option Function(int)? look,
    String? foot,
  }) {
    final panel = begin(title, onBack: onBack);
    final clip = add(panel, 'clip');
    if (foot != null) add(panel, 'options-foot type-small', foot);
    list = add(clip, 'choices');
    room = clip.clientHeight;
    choices = options;
    this.detail = detail;
    this.look = look;
    select((focus ?? choices.indexWhere((c) => c.on)).clamp(0, choices.length - 1));
  }

  /// Until the server has said what there is to choose from.
  void wait(String title, {Action? onBack}) => _await(add(begin(title, onBack: onBack), 'empty'));

  /// Asks for what [fill] needs, which can take a while. Without the server it goes on asking, like a page.
  Future<void> load<T>(String title, Future<T> Function() find, void Function(T found) fill, {Action? onBack}) async {
    wait(title, onBack: onBack);
    bool Function() isStill(web.HTMLElement? panel) =>
        () => page.active && root == panel;
    void failed(Object error) {
      fail(title, error, () => load(title, find, fill, onBack: onBack), onBack: onBack);
      final isFree = isStill(root);
      _giveUp = _askAgain(
        page,
        error,
        _onceThere,
        find,
        isFree: isFree,
        say: (error) => isFree() ? failed(error) : null,
        show: fill,
      );
    }

    final isWanted = isStill(root);
    try {
      final found = await find();
      if (isWanted()) fill(found);
    } on Exception catch (error) {
      if (isWanted()) failed(error);
    }
  }

  /// Instead of choices that the server did not give.
  void fail(String title, Object failure, Action again, {Action? onBack}) {
    final note = add(begin(title, onBack: onBack), 'empty');
    _sign(note, failure);
    choices = [(name: t('try_again'), on: false, choose: again)];
    at = 0;
    highlight(_lit(note));
  }

  /// Until there is something to choose.
  web.HTMLElement begin(String title, {Action? onBack}) {
    clear();
    back = onBack;
    final panel = root = add(parent, 'drawer $style');
    add(panel, 'name', title);
    return panel;
  }

  void select(int index) {
    at = index;
    final strip = Strip.around(count: choices.length, step: size('optionHeight'), extent: room, focus: index);
    lines.show(strip.kept, (i) {
      final choice = choices[i];
      final row = _optionRow(
        list,
        look?.call(i) ?? _option(choice.name, choice.choose, detail: detail?.call(i)),
        style: choice.on ? 'button chosen' : 'button',
      );
      row.style.top = '${i * strip.step}px';
      return row;
    }, (line) => line.remove());
    if (look != null) _tuckChosen(lines.values);
    list.style.transform = 'translateY(-${strip.offset}px)';
    highlight(lines[at]);
  }

  void clear() {
    _giveUp();
    _giveUp = () {};
    root?.remove();
    root = null;
    choices = [];
    detail = null;
    look = null;
    lines.clear((line) => line.remove());
    back = null;
  }

  web.HTMLElement get parent => page.root;
  void highlight(web.HTMLElement row) => page.select(row);

  void closed() {}

  void press(Key key) {
    if (key == Key.up || key == Key.down) {
      if (choices.length < 2) return;
      select((at + (key == Key.down ? 1 : -1)).clamp(0, choices.length - 1));
    } else if (key == Key.ok && choices.isEmpty) {
      return;
    } else if (key == Key.back || key == Key.left || key == Key.ok) {
      final action = key == Key.ok ? choices[at].choose : back;
      clear();
      action?.call();
      if (!open && page.active) closed();
    }
  }
}
