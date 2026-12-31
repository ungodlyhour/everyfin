part of 'pages.dart';

/// The row on Home of what this person asked for. It comes and goes by itself, and nothing else there moves for it.
class _HomeRequests {
  _HomeRequests(this._session, this._page, this._cards) {
    if (_place >= 0) _watch();
  }

  final Session _session;
  final Page _page;
  final Cards _cards;
  List<Action> _stops = const [];

  /// What the row was made from.
  List<BaseItemDto>? _made;

  int get _place => _cards.rows.indexWhere((row) => row.id == Home.requestsId);

  /// It stays as long as the highlight is on it.
  void hold() => _session.home.requests.hold(this, held: _place >= 0 && _cards.remote.row == _place + 1);

  void close() {
    for (final stop in _stops) {
      stop();
    }
    _session.home.requests.hold(this, held: false);
  }

  void _watch() {
    if (_stops.isNotEmpty) return;
    final minutes = Timer.periodic(const Duration(minutes: 1), (_) => _cards.refresh());
    _stops = [_session.outside.requests.revision.listen((_) => _cards.refresh()), minutes.cancel];
  }

  void follow() {
    if (!_page.active) {
      _page.whenBrowsing ??= () {
        _page.whenBrowsing = null;
        follow();
      };
      return;
    }

    final shelves = _session.home.shelves.visible.value ?? const <Shelf>[];
    final shelf = shelves.where((shelf) => shelf.id == Home.requestsId).firstOrNull;
    final place = _place;
    if (shelf == null) {
      if (place >= 0) _cards.removeAt(place);
      return;
    }

    if (_made == shelf.items.value) return;
    _made = shelf.items.value;
    final row = _outsideTitles(_session, shelf);
    if (place >= 0) return _cards.replace(place, row);
    final above = {for (final other in shelves.takeWhile((other) => other != shelf)) other.id};
    _cards.insert(_cards.rows.where((row) => above.contains(row.id)).length, row);
    _watch();
  }
}
