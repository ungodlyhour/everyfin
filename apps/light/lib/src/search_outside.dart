part of 'pages.dart';

/// What the search shows of what is not in the library, and of what this person asked for.
class _SearchOutside {
  _SearchOutside(this._session, {required this.onOffers, required this.onState, required this.onChange});

  /// Rows that say themselves how they stand, and never hold up the others.
  static const _kinds = {ShelfKind.ownRequests, ShelfKind.forYou, ShelfKind.notInLibrary};
  static bool has(Shelf shelf) => _kinds.contains(shelf.kind);

  final Session _session;

  /// Hears when there is something else to pick without typing, when the row below what was found comes or goes, and when
  /// there is something new to say about a title.
  final Action onOffers, onState, onChange;
  Outside get _outside => _session.outside;

  /// What somebody could ask for is no business of the six places.
  bool get _isOffered => _outside.isOn && !_session.usesSimpleHome;
  Action? _stop;
  List<Action> _offers = const [];

  /// The row for the end of what [session] finds in [library], as [Search.beyond] wants it.
  static Shelf? Function(String term, List<Shelf> above)? beyond(Session session, BaseItemDto? library) =>
      session.outside.isOn
      ? (term, above) => session.outside.requests.newSearchShelf(term, above: above, library: library)
      : null;

  void open() {
    var isOn = _outside.isOn;
    // It can come later than the page, and be taken away while that is open.
    _stop = _outside.seerr.state.listen((_) {
      if (isOn == _outside.isOn) return;
      isOn = _outside.isOn;
      _followOffers();
      onState();
    });
    _followOffers();
  }

  void _followOffers() {
    for (final stop in _offers) {
      stop();
    }
    _offers = [
      if (_outside.isOn) _outside.requests.revision.listen((_) => onChange()),
      if (_isOffered) ...[
        _outside.discover.own.listen((_) => onOffers()),
        _outside.mixed.row.listen((_) => onOffers()),
        Timer.periodic(waitingLife, (_) => _outside.mixed.checkDay()).cancel,
      ],
    ];
  }

  void close() {
    _stop?.call();
    for (final stop in _offers) {
      stop();
    }
  }

  /// What there is to pick without typing, where the search is about everything. [usual] is what the library has.
  List<Shelf> offersAmong(List<Shelf> usual) {
    if (!_isOffered) return usual;
    final mixed = _outside.mixed.row.value;
    return [?_outside.discover.own.value, if (mixed != null) mixed else ...usual];
  }

  Future<void> suggest({required bool Function() isWanted}) async {
    if (!_isOffered) return;
    await _outside.discover.ensureOwn();
    if (_isOffered && isWanted()) await _outside.mixed.load();
  }
}
