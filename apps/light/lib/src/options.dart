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
  static const shown = 9;
  String? Function(int)? detail, icon;

  void show(
    String title,
    List<_Choice> options, {
    int? focus,
    Action? onBack,
    String? Function(int)? detail,
    String? Function(int)? icon,
  }) {
    clear();
    final panel = root = add(parent, 'drawer $style');
    add(panel, 'name', title);
    list = add(add(panel, 'clip'), 'choices');
    choices = options;
    this.detail = detail;
    this.icon = icon;
    back = onBack;
    select((focus ?? choices.indexWhere((c) => c.on)).clamp(0, choices.length - 1));
  }

  void select(int index) {
    at = index;
    final first = (index - shown ~/ 2).clamp(0, choices.length > shown ? choices.length - shown : 0);
    final step = style == 'live-options' ? size('navHeight') + size('lineInset') : size('optionHeight');
    lines.show(Iterable.generate(shown, (i) => first + i).takeWhile((i) => i < choices.length), (i) {
      final choice = choices[i];
      final row = add(list, choice.on ? 'button chosen' : 'button');
      if (icon?.call(i) case final glyph?) add(row, 'glyph $glyph');
      add(row, 'option-label', choice.name);
      if (detail?.call(i) case final text?) add(row, 'option-detail type-small', text);
      row.style.top = '${i * step}px';
      return row;
    }, (line) => line.remove());
    list.style.transform = 'translateY(-${first * step}px)';
    highlight(lines[at]);
  }

  void clear() {
    root?.remove();
    root = null;
    choices = [];
    detail = icon = null;
    lines.clear((line) => line.remove());
    back = null;
  }

  web.HTMLElement get parent => page.root;
  void highlight(web.HTMLElement row) => page.select(row);

  void closed() {}

  void press(Key key) {
    if (key == Key.up || key == Key.down) {
      select((at + (key == Key.down ? 1 : -1)).clamp(0, choices.length - 1));
    } else if (key == Key.back || key == Key.left || key == Key.ok) {
      final action = key == Key.ok ? choices[at].choose : back;
      clear();
      action?.call();
      if (!open && page.active) closed();
    }
  }
}
