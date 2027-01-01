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
  static const most = 9;
  int get step => style == 'live-options' ? size('navHeight') + size('lineInset') : size('optionHeight');

  /// How many lines there is room for.
  late int shown;
  String? Function(int)? detail;
  _Option Function(int)? look;

  void show(
    String title,
    List<_Choice> options, {
    int? focus,
    Action? onBack,
    String? Function(int)? detail,
    _Option Function(int)? look,
  }) {
    final panel = _begin(title, onBack);
    final clip = add(panel, 'clip');
    list = add(clip, 'choices');
    shown = min(most, (panel.clientHeight - clip.offsetTop - size('panelInset')) ~/ step);
    choices = options;
    this.detail = detail;
    this.look = look;
    select((focus ?? choices.indexWhere((c) => c.on)).clamp(0, choices.length - 1));
  }

  /// Until the server has said what there is to choose from.
  void wait(String title, {Action? onBack}) => _await(add(_begin(title, onBack), 'empty'));

  /// Instead of choices that the server did not give.
  void fail(String title, Object failure, Action again, {Action? onBack}) {
    final note = add(_begin(title, onBack), 'empty');
    _sign(note, failure);
    choices = [(name: t('try_again'), on: false, choose: again)];
    at = 0;
    highlight(_lit(note));
  }

  web.HTMLElement _begin(String title, Action? onBack) {
    clear();
    back = onBack;
    final panel = root = add(parent, 'drawer $style');
    add(panel, 'name', title);
    return panel;
  }

  void select(int index) {
    at = index;
    final first = (index - shown ~/ 2).clamp(0, choices.length > shown ? choices.length - shown : 0);
    lines.show(Iterable.generate(shown, (i) => first + i).takeWhile((i) => i < choices.length), (i) {
      final choice = choices[i];
      final row = _optionRow(
        list,
        look?.call(i) ?? _option(choice.name, choice.choose, detail: detail?.call(i)),
        style: choice.on ? 'button chosen' : 'button',
      );
      row.style.top = '${i * step}px';
      return row;
    }, (line) => line.remove());
    if (look != null) _tuckChosen(lines.values);
    list.style.transform = 'translateY(-${first * step}px)';
    highlight(lines[at]);
  }

  void clear() {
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
