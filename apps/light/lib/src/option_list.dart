part of 'pages.dart';

/// Choices below each other on a page, as one stop for the remote: OptionList in the client.
class _OptionList extends _Options {
  _OptionList(Page page, this.parent) : super(page, 'listed');

  @override
  final web.HTMLElement parent;
  List<_Option> _rows = const [];
  bool _hasMoved = false;

  /// Whether the remote is on it, and not on what is beside it.
  bool isLit = true;

  /// Whoever has gone to one of them stays there when others come.
  void fill(List<_Option> rows, {int focus = 0}) {
    List<String> names(List<_Option> rows) => [for (final row in rows) row.name];
    final next = _hasMoved ? followHighlight(at, from: names(_rows), to: names(rows)) : focus;
    _rows = rows;
    show(
      '',
      [for (final row in rows) (name: row.name, on: false, choose: row.choose)],
      look: (index) => rows[index],
      focus: next,
    );
  }

  @override
  web.HTMLElement begin(String title, {Action? onBack}) {
    clear();
    return root = add(parent, 'library-options $style');
  }

  @override
  void select(int index) {
    root!.classList.toggle('with-faces', _rows.any((row) => row.picture != null));
    super.select(index);
  }

  @override
  void highlight(web.HTMLElement row) => isLit ? page.select(row) : null;

  /// For when the remote comes back to it.
  void light() {
    isLit = true;
    highlight(lines[at]);
  }

  void use(Key key) {
    switch (key) {
      case Key.ok:
        choices[at].choose();
      case Key.up || Key.down:
        _hasMoved = true;
        select((at + (key == Key.down ? 1 : -1)).clamp(0, choices.length - 1));
      case _:
        break;
    }
  }
}
