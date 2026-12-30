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
  String? Function(int)? detail;

  void show(String title, List<_Choice> options, {int? focus, Action? onBack, String? Function(int)? detail}) {
    clear();
    final panel = root = add(page.root, 'drawer $style');
    add(panel, 'name', title);
    list = add(add(panel, 'clip'), 'choices');
    choices = options;
    this.detail = detail;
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
      add(row, 'option-label', choice.name);
      if (detail?.call(i) case final text?) add(row, 'option-detail type-small', text);
      row.style.top = '${i * step}px';
      return row;
    }, (line) => line.remove());
    list.style.transform = 'translateY(-${first * step}px)';
    page.select(lines[at]);
  }

  void clear() {
    root?.remove();
    root = null;
    choices = [];
    lines.clear((line) => line.remove());
    back = null;
  }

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
