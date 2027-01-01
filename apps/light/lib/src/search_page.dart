part of 'pages.dart';

extension Find on App {
  /// Finds things by name, first of all in [view] for whoever comes from there.
  void searchPage(Session session, Action back, {BaseItemDto? view}) => _SearchPage(this, session, back, view).show();
}

/// What was found appears while somebody types, beside the keys: SearchView in the client. Until then there are earlier
/// searches, and something to pick without typing.
class _SearchPage {
  _SearchPage(this._app, this._session, this._back, this._view) {
    _lookIn(_view);
  }

  final App _app;
  final Session _session;
  final Action _back;

  /// Where to look at first, with the choice to look everywhere.
  final BaseItemDto? _view;

  late Page _page;
  late Search _search;
  Shelves _offered = Shelves();
  List<Shelf>? _local;
  Shelves _found = Shelves();

  /// What the server found last. It stays there until it has found something else.
  List<Shelf> _below = const [];

  /// What fits to the text, as far as this TV knows.
  Guess? _guess;
  Action? _stopGuess;
  String _typed = '';

  /// What [_found] is about. Empty as long as nothing was searched for.
  String _searched = '';

  /// What the server has answered for.
  String _answered = '';
  Timer? _wait;

  /// What they were allowed to see when all of this was found, see [TitleNames.limit].
  late String? _limit = _session.names.limit;

  /// Whether somebody types with the number keys of the remote, and has not touched the others since.
  bool _isDialling = false;
  bool _isAmongResults = false;

  /// Whether OK after a number waits for what that finds.
  bool _isAwaited = false;
  Titles? _history;

  PersonPreferences get _preferences => _session.preferences;
  List<BaseItemDto?> get _places => _view == null ? const [] : [_view, null];
  Shelves get _shown => _searched.isEmpty ? _offered : _found;

  late final _outside = _SearchOutside(
    _session,
    onOffers: _showOffers,
    onState: () {
      _lookIn(_search.library);
      _draw();
    },
    onChange: () => _rows.refresh(),
  );

  late final _keys = _SearchKeys(
    onType: (text) => _change(_typed + text),
    onNumber: (digit) => _typeNumber(digit, isDialled: false),
    onErase: _erase,
    onTurn: () {
      _preferences.isSearchPadOn.value = !_preferences.isSearchPadOn.value;
      _draw();
    },
    onWord: _change,
    onPlace: (index) {
      _lookIn(_places[index]);
      _draw();
    },
  );

  late final _rows =
      _ShelfRows(
          _session,
          describeEmpty: () => _searched.isEmpty ? t('search_hint') : t('search_empty', {'term': _read(_searched)}),
          resume: show,
          dress: (row) => _session.usesSimpleHome ? row.enlarged : row,
          width: () => widthOf('canvas') - size('keyboard') - size('gutter'),
        )
        ..onOpen = _remember
        ..onButton = (_, column) {
          final term = _preferences.searches.value.elementAtOrNull(column);
          term == null ? _preferences.searches.value = const [] : unawaited(_searchAgain(term));
        };

  void show() {
    final page = _page = _app.open('search', _back);
    if (page.bar == null) page.root.classList.add('alone');
    if (_view != null) avatar(add(page.root, 'corner'), _session, _session.account);
    _keys.open(page);
    final stops = [
      _session.names.revision.listen((_) => _onNames()),
      _preferences.searches.listen((_) => _draw()),
      _session.library.revision.listen((_) {
        for (final shelves in [_offered, _found]) {
          if (shelves != _shown) shelves.note(_session.library.change);
        }
      }),
    ];
    page
      ..press = _press
      ..hold = _rows.hold
      ..control = _rows.control
      ..isBegun = (() => _isDialling)
      ..onHeldOk = (() {
        if (!_isAmongResults && _keys.isErasing) _erase();
      })
      ..onDigit = ((digit) {
        if (digit != '-') _dial(digit);
      })
      ..leave = () {
        _wait?.cancel();
        for (final stop in stops) {
          stop();
        }
        _outside.close();
        _rows.close();
      };
    _rows.open(page, isLit: () => _isAmongResults);
    _outside.open();
    _session.names.want();
    if (_typed.trim() != _searched) _findSoon();
    _draw();
    unawaited(_settle());
  }

  void _lookIn(BaseItemDto? library) {
    final session = _session;
    _search = Search(
      client: session.client,
      logger: _app.platform.log,
      background: const PageBackground(),
      now: _app.platform.clock.now,
      names: session.names,
      begun: session.home.begun,
      library: library,
      beyond: _SearchOutside.beyond(session, library),
    );
    _offered = Shelves();
    _local = null;
    unawaited(_offer(_search));
    if (_searched.isEmpty) return;
    _below = const [];
    _makeGuess(_typed);
    unawaited(_find());
  }

  Future<void> _offer(Search search) async {
    final rows = await search.getSuggestions();
    if (search != _search) return;
    _local = rows;
    _showOffers();
    if (_searched.isEmpty) await _suggest();
  }

  void _showOffers() {
    final local = _local;
    if (local != null) _offered.show(_search.library == null ? _outside.offersAmong(local) : local);
  }

  Future<void> _suggest() async {
    if (_search.library == null) await _outside.suggest(isWanted: () => _searched.isEmpty);
  }

  void _change(String typed) {
    _typed = typed;
    _wait?.cancel();
    _isAwaited = false;
    _rows.startOver();
    if (typed.trim().isEmpty) {
      _forget();
    } else {
      if (_searched.isEmpty) _session.names.want();
      _makeGuess(typed);
      _findSoon();
    }
    _draw();
    unawaited(_settle());
  }

  void _findSoon() {
    _wait?.cancel();
    _wait = Timer(delay('searchDelay'), () => unawaited(_find()));
  }

  /// What this TV knows is there with every press. The server is asked once somebody takes a breath.
  void _makeGuess(String typed) {
    final guess = _search.guess(typed);
    // Rows with the same ID stay as they are, so the cards would come to the one before.
    if (guess != null && guess.shelf.id == _guess?.shelf.id) return;
    _dropGuess();
    _guess = guess;
    if (guess == null) return;
    _stopGuess = guess.shelf.items.listen((_) => _draw());
    _found.show([guess.shelf, ..._below]);
    _searched = typed.trim();
  }

  void _dropGuess() {
    _stopGuess?.call();
    _stopGuess = null;
    _guess = null;
  }

  void _forget() {
    _found = Shelves();
    _below = const [];
    _dropGuess();
    _searched = _answered = '';
    _isDialling = false;
    unawaited(_suggest());
  }

  Future<void> _find() async {
    final (search, guess, typed) = (_search, _guess, _typed);
    final found = await search.find(typed.trim(), guess: guess);
    // Somebody may have typed on, or be looking somewhere else.
    if (typed != _typed || search != _search || guess != _guess) return;
    final rows = [...found.where(_mayHold)];
    _below = [...rows.where((row) => row != guess?.shelf)];
    _searched = _answered = typed.trim();
    _found.show(rows);
    if (!_page.root.isConnected) return;
    _draw();
    unawaited(_settle());
  }

  /// Nobody is asked for what cannot be opened here.
  bool _mayHold(Shelf shelf) =>
      shelf.kind != ShelfKind.itemKind ||
      shelf.all!.kinds.any((kind) => _canReach(_session, BaseItemDto.of(id: '', type: kind, channelId: '')));

  Future<void> _searchAgain(String term) async {
    _change(term);
    _wait?.cancel();
    await _find();
  }

  /// Marks the page once everything is there that was asked for.
  Future<void> _settle() async {
    final (root, shown, typed) = (_page.root, _shown, _typed);
    root.classList.remove('ready');
    if (typed.trim() != _answered) return;
    await shown.answer;
    await shown.ensure();
    if (shown != _shown || typed != _typed) return;
    _rows.settle();
    root.classList.add('ready');
  }

  /// Nobody knows later what number keys stood for, so then it is the word that led to [item].
  void _remember(BaseItemDto? item) {
    if (_searched.isEmpty) return;
    final word = hasNumberKeys(_searched) && item != null ? _guess?.wordOf(item) : null;
    _preferences.rememberSearch(word ?? _read(_searched));
  }

  String _read(String typed) => hasNumberKeys(typed) ? _guess?.reading ?? withDigits(typed) : typed;

  void _typeNumber(String digit, {required bool isDialled}) {
    _preferences.isSearchPadOn.value = true;
    _isDialling = isDialled;
    _change(_typed + numberKey(digit));
  }

  void _erase() {
    if (_typed.isNotEmpty) _change(_typed.substring(0, _typed.length - 1));
  }

  /// Also while the highlight is on what was found, because that is what the digits of a remote are for on this page.
  void _dial(String digit) {
    _isAmongResults = false;
    _keys.begin();
    _typeNumber(digit, isDialled: true);
  }

  void _onNames() {
    final before = _limit;
    _limit = _session.names.limit;
    if (before != null && before != _limit) {
      // They may no longer see what is here.
      _found = Shelves();
      _dropGuess();
      _lookIn(_search.library);
      _session.names.want();
      return _draw();
    }

    // Nothing moves under somebody who chooses.
    if (_typed.isEmpty || _isAmongResults) return;
    final guess = _guess;
    _makeGuess(_typed);
    if (_guess == guess) return;
    _findSoon();
    _draw();
  }

  void _draw() {
    if (!_page.root.isConnected) return;
    _keys.draw(
      _typed,
      guess: _guess,
      isPad: _preferences.isSearchPadOn.value,
      isResting: _isDialling,
      places: [for (final place in _places) place?.name ?? t('search_everywhere')],
      place: _places.indexOf(_search.library),
    );
    _rows
      ..above = [if (_searched.isEmpty) ?_pastSearches()]
      ..show(_shown);
    if (_isAwaited && _typed.trim() == _searched && _rows.hasRows) _isAmongResults = true;
    _isAmongResults ? _rows.select() : _keys.light();
  }

  Titles? _pastSearches() {
    final searches = _preferences.searches.value;
    if (searches.isEmpty) return null;
    final names = [...searches, t('search_forget')];
    final shown = _history?.items.map((item) => item.name);
    if (shown != null && shown.length == names.length && shown.indexed.every((at) => at.$2 == names[at.$1])) {
      return _history;
    }

    return _history = Titles(
      t('search_history'),
      [for (final name in names) BaseItemDto.of(name: name)],
      strip: true,
      icons: [for (final _ in searches) null, 'delete'],
    );
  }

  void _press(Key key) {
    if (key == Key.back) return _isDialling ? _erase() : _back();
    if (_isDialling) return _stir(key);
    if (_isAmongResults) {
      if (_rows.press(key)) return;
      if (key == Key.up) return _page.upToMusic();
      if (key != Key.left) return;
      _isAmongResults = false;
      _keys
        ..begin()
        ..light();
      return;
    }

    if (_keys.press(key)) return;
    if (key == Key.up) return _page.upToMusic();
    if (key == Key.right) _goToResults();
  }

  /// Whoever has typed with the remote wants to go on to what that found, or to use the keys here after all.
  void _stir(Key key) {
    if (key == Key.right || key == Key.ok && _typed.trim() == _searched) return _goToResults();
    if (key == Key.ok) {
      _isAwaited = true;
      return;
    }

    _isDialling = false;
    _draw();
  }

  /// Stays where it is while there is nothing to go to.
  void _goToResults() {
    if (!_rows.hasStop) return;
    _isDialling = false;
    _isAmongResults = true;
    _draw();
  }
}
