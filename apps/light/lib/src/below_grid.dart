part of 'pages.dart';

/// The row below a grid of cards, with what the library lacks of the same collection.
class _BelowGrid {
  _BelowGrid(this._page, this._session, this._track, this._around);

  final Page _page;
  final Session _session;
  final web.Element _track;
  final _DetailOutside _around;
  Timer? _rest;
  _Line? _line;

  Titles? get _titles => _around.missingRow;

  /// Null while the highlight is elsewhere.
  BaseItemDto? get selected => switch ((_around.column, _titles)) {
    (final column?, final titles?) => titles.items[column],
    _ => null,
  };

  /// [draw] draws all of the page anew, and [isDown] says whether the highlight is among the cards.
  void open(Action draw, {required bool Function() isDown}) => _around
    ..follow(_page, isDown: isDown, onChange: draw, onRefresh: () => _line?.refresh())
    ..ready();

  void close() {
    _rest?.cancel();
    _around.close();
    _line?.remove();
  }

  void look() => _around.look();

  /// Whether [key] was for this row. From the [isLast] row of the grid Down leads here.
  bool move(Key key, {required bool isLast}) {
    final titles = _titles;
    if (titles == null) return false;
    final column = _around.column;
    if (column == null) {
      if (key != Key.down || !isLast) return false;
      _around.column = 0;
      return true;
    }

    switch (key) {
      case Key.up:
        _around.column = null;
      case Key.left || Key.right:
        _around.column = (column + (key == Key.left ? -1 : 1)).clamp(0, titles.items.length - 1);
      case Key.down || Key.ok || Key.back:
        break;
    }
    return true;
  }

  /// Puts it at [top] below the first row of the page, and moves that away while the highlight is here.
  void show(int top, {required bool isNear}) {
    _rest?.cancel();
    final titles = _titles;
    if (titles == null) {
      _line?.remove();
      _line = null;
      return;
    }

    final column = _around.column;
    final line = _line ??= _Line(_session, _track, titles, top, widthOf('canvas') - size('gutter'));
    line.root.style.top = '${top}px';
    line.scroll(column ?? 0);
    if (isNear || column != null) _rest = Timer(delay('restDelay'), () => line.load(column ?? 0));
    if (column == null) return;
    (_track as web.HTMLElement).style.transform = 'translateY(${size('peek') - top}px)';
    _page.select(line.at(column));
  }
}
