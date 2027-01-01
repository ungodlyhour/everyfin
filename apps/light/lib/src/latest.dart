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

  /// What is known since then, as long as whoever is on the page does something that this would get in the way of.
  T? _next;
  T get newest => _next ?? found;

  /// Whether the last answer did not come because nobody could be reached.
  bool _isAway = false;

  /// The library that [found] is from.
  int _revision;
  Future<void>? _asking;
  Page? _page;
  late List<Object?> Function(T found) _say;
  late Action _show;
  Action? _onSame;

  int get _now => _session.library.revision.value;

  /// Once it is as the library is, or that cannot be had.
  Future<void> get settled async => _asking;

  /// Goes on with all that is known by now, for a page that opens.
  void resume(T Function(T found, LibraryChange change) mark) {
    found = mark(newest, _session.library.change);
    _next = null;
  }

  /// Keeps [page] as the library is until what this returns is called. [say] is all of it that can be seen, and [show]
  /// makes the page anew. A page of which more can be seen later hears [onSame] when it has to go on with other lists.
  Action follow(
    Page page, {
    required T Function(T found, LibraryChange change) mark,
    required List<Object?> Function(T found) say,
    required Action show,
    Action? onSame,
  }) {
    _page = page;
    _say = say;
    _show = show;
    _onSame = onSame;
    _renew();
    final stop = _session.library.revision.listen((_) {
      _adopt(mark(newest, _session.library.change));
      _renew();
    });
    // What could not be had is asked for once more.
    final again = _WhileSeen(page, every: () => retryDelay, onTurn: () => _isAway ? _renew() : null);
    return () {
      stop();
      again.stop();
    };
  }

  /// One answer at a time, however much is going on in the library.
  void _renew() {
    _isAway = false;
    _asking ??= _ask().whenComplete(() => _asking = null);
  }

  Future<void> _ask() async {
    try {
      while (_revision != _now && _page!.root.isConnected) {
        final revision = _now;
        final latest = await _find();
        if (revision != _now) continue;
        _revision = revision;
        _adopt(latest);
      }
    } on Object catch (error) {
      _isAway = error is ServerUnreachable;
      _session.platform.log.debug('Could not renew a page: $error');
    }
  }

  void _adopt(T latest) {
    final isWaiting = _next != null;
    _next = latest;
    if (_onSame == null && _isSame) return _take();
    if (!isWaiting) _page!.whenFree(_take);
  }

  bool get _isSame => isSameJson(_say(found), _say(_next!));

  void _take() {
    if (_next == null) return;
    if (!_isSame) return _page!.app._show(_page!, _show);
    found = _next!;
    _next = null;
    _onSame?.call();
  }
}

/// Both answers, or the first thing that went wrong. Waiting for a record wraps that in an error of its own, which says
/// nothing to anybody.
Future<(A, B)> _both<A, B>(Future<A> one, Future<B> other) async {
  await Future.wait([one, other], eagerError: true);
  return (await one, await other);
}

/// All of [item] that can be seen. An answer to a mark says less about it than the whole item does.
Object _visible(BaseItemDto item) => {
  ...item.json,
  'UserData': [item.isPlayed, item.isFavorite, item.unplayedCount, item.progress],
};

/// How many of a long list are in sight before the one somebody is on, or after it, at most.
const _inSight = 30;

/// The same of a [list] that comes in parts, as far as it is in sight around [index].
List<Object?> _visibleIn(PagedList<BaseItemDto> list, int index) {
  final total = list.total ?? 0;
  return [
    total,
    for (var i = max(0, index - _inSight); i < min(total, index + _inSight); i++)
      if (list[i] case final item?) _visible(item) else null,
  ];
}

/// Loads what is in sight around where somebody is by then in a [list], which may be shorter than the one before.
Future<void> _loadAround(PagedList<BaseItemDto> list, int Function() index) async {
  int place() => list.total == null ? index() : index().clamp(0, max(0, list.total! - 1));
  int at;
  do {
    at = place();
    await list.visit(at);
    if (list.failure case final error?) throw error;
  } while (at != place() && list[place()] == null);
  await Future.wait([list.ensure(place() - _inSight), list.ensure(place() + _inSight)]);
}
