part of 'pages.dart';

/// What a page is about, as the library has it: LoadView with reloadOn in the client. What somebody marks, here or
/// elsewhere, is seen at once, and the rest once the server has said it. The page stays as it is until then, and when that
/// is nothing new.
class _Latest<T extends Object> {
  _Latest(this._session, this.found, this._find, {int? since}) : _revision = since ?? _session.library.revision.value;

  /// What [find] says now. Anything that changes while that is on its way is asked for as soon as somebody sees it.
  static Future<_Latest<T>> load<T extends Object>(Session session, Future<T> Function() find) async {
    final since = session.library.revision.value;
    return _Latest(session, await find(), find, since: since);
  }

  final Session _session;
  final Future<T> Function() _find;
  T found;

  /// The library that [found] is from.
  int _revision;
  Future<void>? _asking;
  Page? _page;
  late List<Object?> Function(T found) _say;
  late Action _show;

  int get _now => _session.library.revision.value;

  /// Once it is as the library is, or that cannot be had.
  Future<void> get settled async => _asking;

  /// Keeps [page] as the library is until what this returns is called. [say] is all of it that can be seen, and [show]
  /// makes the page anew.
  Action follow(
    Page page, {
    required T Function(T found, LibraryChange change) mark,
    required List<Object?> Function(T found) say,
    required Action show,
  }) {
    _page = page;
    _say = say;
    _show = show;
    _renew();
    return _session.library.revision.listen((_) {
      _adopt(mark(found, _session.library.change));
      _renew();
    });
  }

  /// One answer at a time, however much is going on in the library.
  void _renew() => _asking ??= _ask().whenComplete(() => _asking = null);

  Future<void> _ask() async {
    try {
      while (_revision != _now && _page!.root.isConnected) {
        final revision = _now;
        final latest = await _find();
        if (revision != _now) continue;
        _revision = revision;
        _adopt(latest);
      }
    } on Exception catch (error) {
      _session.platform.log.debug('Could not renew a page: $error');
    }
  }

  void _adopt(T latest) {
    final isSame = isSameJson(_say(found), _say(latest));
    found = latest;
    if (!isSame) _page!.whenFree(() => _page!.app._show(_page!, _show));
  }
}

/// All of [item] that can be seen. An answer to a mark says less about it than the whole item does.
Object _visible(BaseItemDto item) => {
  ...item.json,
  'UserData': [item.isPlayed, item.isFavorite, item.unplayedCount, item.progress],
};

/// The same of a whole [list]. Of one that comes in parts nobody knows what the rest of it says, so that is never like
/// another one.
Object _visibleIn(PagedList<BaseItemDto> list) {
  final items = [for (var i = 0; i < (list.total ?? 0); i++) list[i]];
  return items.contains(null) ? list : [...items.nonNulls.map(_visible)];
}
