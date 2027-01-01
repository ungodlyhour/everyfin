part of 'pages.dart';

/// Whether there is anybody here to choose something with, and a server that can help with it: offersPicks in the client.
/// Until somebody opens the page nothing is made or asked for it.
bool _offersPicks(Session session) =>
    session.plugin.offer(PluginFeature.picks).value != null &&
    session.profile.canPlayMedia &&
    Picks.isLikelyFor(session.account, accounts: session.platform.accounts, store: session.platform.store);

extension Picking on App {
  /// Finds something for everybody in front of this TV. What they have found there stays while they look closer at it or
  /// play it, until they go [back] or on to another place.
  void pick(Session session, Action back) {
    final page = _PicksPage(this, session, back);
    _picking.add(page);
    page.show();
  }

  void _endPicks() {
    for (final page in _picking) {
      page._close();
    }
    _picking.clear();
  }

  /// Has somebody begin there who said so before they were in: LinkHost in the client.
  void _pickAsWished(Session session, Action back) {
    final isWished = _wishesPicks;
    _wishesPicks = false;
    if (isWished && _offersPicks(session)) pick(session, back);
  }

  void _tellPicks(Session session, PickNews news) {
    if (session == this.session) _sayPicks(describePickNews(news, host: session.person));
  }

  void _sayPicks(String text) => toasts.show(text, icon: 'sofa', subject: 'picks');

  /// The server has refused somebody who sits here. It may only have been this once.
  Future<void> _checkSignIn(Account account) async {
    try {
      if (!await SignInCheck.isRefused(platform.clientOf(account), account)) return;
      toasts.show(t('signed_out_by_server', {'name': account.userName}), icon: 'signOut');
      await accounts.expire(account.token!);
    } on Exception catch (error) {
      platform.log.debug('Could not check the sign-in: $error');
    }
  }
}

/// The lines of the page that the remote can be on.
enum _PickLine { people, picks, tools }

/// Who is here, a handful of titles that suit all of them, and others with one press: PicksPage in the client. It outlives
/// what is opened from it.
class _PicksPage {
  _PicksPage(this.app, this.session, this.back) {
    _stops = [
      _picks.offer.listen((offer) => offer == null ? _leave() : null),
      app.accounts.all.listen((_) => _onAccounts()),
      session.player.state.listen((state) => state.phase == QueuePhase.idle ? _renew() : null),
      session.library.revision.listen((_) => _onChange(session.library.change)),
      session.isUnnoted.listen((_) => _draw()),
      session.devices.current.listen((_) => _draw()),
      session.player.isDirected.listen((_) => _draw()),
      session.listening.song.listen((_) => _draw()),
      _round.people.listen((_) => _draw()),
      _round.wish.listen((_) => _draw()),
      _round.time.listen((_) => _draw()),
      _round.state.listen(_onState),
      // On the server the round ends when nobody asks anything for a while, also while a film plays that they chose.
      Timer.periodic(picksKeepInterval, (_) => unawaited(_round.keep())).cancel,
    ];
  }

  final App app;
  final Session session;
  final Action back;
  Picks get _picks => session.picks;
  late final PickRound _round = _picks.open();
  late final List<Action> _stops;

  /// Those who have entered their PIN here.
  final _proven = <String>{};

  /// What somebody has played or marked, here or on its own page, until it is known whether it is still new to them.
  final _touched = <Pick>{};

  /// Where the highlight is from the start: on what there is to choose, or on who else is here.
  late _PickLine _line = _round.people.value.length > 1 ? _PickLine.picks : _PickLine.people;
  late final _places = {_PickLine.people: _firstPerson, _PickLine.picks: 0, _PickLine.tools: 0};
  Map<_PickLine, List<web.HTMLElement>> _elements = {for (final line in _PickLine.values) line: const []};
  List<Action> _tools = const [];
  String? _firstPick;

  late Page _page;
  late Backdrop _backdrop;
  late web.HTMLElement _faces, _words, _cards, _instead, _buttons, _notes, _why;
  late _Heading _heading;
  String _drawn = '', _drawnPeople = '';

  PickState get _state => _round.state.value;
  List<Account> get _people => [_round.host, ..._picks.others];
  List<Pick> get _handful => _state.phase == PickPhase.ready ? _state.handful : const [];
  Pick? get _shown => _handful.elementAtOrNull(_places[_PickLine.picks]!);

  /// Whether there are words in the place of something to choose from.
  bool get _isEmpty => switch (_state.phase) {
    PickPhase.alone || PickPhase.failed => true,
    PickPhase.ready => _state.picks.isEmpty,
    PickPhase.looking => false,
  };

  /// Whoever comes here most likely wants somebody who is not ticked yet, and first of all the one who only has to enter a
  /// PIN.
  int get _firstPerson {
    final missing = _picks.findLikely().where((account) => !_round.has(account)).firstOrNull;
    return max(0, _people.indexWhere((one) => missing == null ? !_round.has(one) : one.id == missing.id));
  }

  void show() {
    // The server can have given it up while something else was in front.
    if (_round.isClosed) return back();
    final page = _page = app.open('picks', back);
    for (final (page: below, holds: _) in app._below) {
      below.backdrop?.rest();
    }
    _backdrop = Backdrop(page, session);
    _drawn = _drawnPeople = '';
    final sheet = add(page.root, 'picks-sheet');
    final head = add(sheet, 'picks-head');
    final title = add(head, 'picks-title');
    add(title, 'type-title', t('picks'));
    add(title, 'type-small', t('picks_who'));
    _faces = add(add(head, 'picks-people'), 'picks-faces');
    _words = add(sheet, 'picks-words');
    _why = add(_words, 'picks-why type-label');
    _heading = _Heading(_words);
    waiting(_words);
    _instead = add(sheet, 'picks-instead');
    _cards = add(sheet, 'picks-cards');
    _buttons = add(sheet, 'picks-tools');
    _notes = add(sheet, 'picks-notes type-small');
    _corner(page, session);
    // The song comes along from the page below, and goes back there.
    final pageOfSong = app.music?.page;
    final isSongBelow = pageOfSong != null && pageOfSong != page;
    if (isSongBelow) app.music!.attach(page);
    page
      ..resume = show
      ..press = _press
      ..hold = _openMenu
      ..control = (request) {
        if (request.isPlay && _line == _PickLine.picks) _playShown();
      }
      ..leave = () {
        _backdrop.dispose();
        if (isSongBelow && pageOfSong.root.isConnected) app.music?.attach(pageOfSong);
      };
    _draw();
  }

  void _close() {
    for (final stop in _stops) {
      stop();
    }
    _round.close();
  }

  void _leave() {
    app._picking.remove(this);
    _close();
    _page.whenInFront(_page.back);
  }

  void _onAccounts() {
    final known = {for (final account in _people) account.id};
    _round.people.value.where((account) => !known.contains(account.id)).toList().forEach(_round.leave);
    _draw();
  }

  void _onState(PickState state) {
    // More of them can come while somebody looks at these.
    final first = state.handful.firstOrNull?.item.id;
    if (first != _firstPick) _places[_PickLine.picks] = 0;
    _firstPick = first;
    _draw();
    if (state.phase == PickPhase.ready) _prepareNext();
  }

  /// Has the pictures of the next handful there before anybody asks for it.
  void _prepareNext() {
    for (final pick in _state.picks.skip(_state.from + handfulOfPicks).take(handfulOfPicks)) {
      if (pick.item.poster case final poster?) {
        final (wide, high) = (pixels(widthOf('poster')), pixels(heightOf('poster')));
        (web.document.createElement('img') as web.HTMLImageElement).src =
            '${poster.uriWithin(session.client, width: wide, height: high)}';
      }
    }
  }

  void _onChange(LibraryChange change) {
    if (change.isAnything) return;
    _touched.addAll(_state.picks.where((pick) => change.isAbout([pick.item, pick.start])));
    _renew();
  }

  /// Nobody sees it while something plays.
  void _renew() {
    if (!session.player.isIdle) return;
    _touched.forEach(_renewAfter);
    _touched.clear();
  }

  /// Whatever somebody has begun is new to them no more, and whoever has a limit has less time left.
  Future<void> _renewAfter(Pick touched) async {
    try {
      if (!await _picks.hasBegun(touched) || _round.isClosed) return;
      _round.time.value == null ? _round.drop(touched) : unawaited(_round.look());
    } on Exception catch (error) {
      session.platform.log.debug('Nobody knows how far they have watched: $error');
    }
  }

  void _draw() {
    // Something that was opened from here is in front. All of it is drawn once they come back.
    if (!_page.root.isConnected) return;
    _drawPeople();
    _drawTools();
    _drawNotes();
    _drawPicks();
    _light();
  }

  void _drawPeople() {
    final people = _people;
    _page.root.classList.toggle('with-eye', session.isUnnoted.value);
    final drawn = [
      for (final account in people)
        '${account.id} ${account.userName} ${account.imageTag} ${_round.has(account)} ${_isLocked(account)}',
    ].join('\n');
    // Their pictures would flicker on an old TV if they came anew with each step of the remote.
    if (drawn != _drawnPeople) {
      _drawnPeople = drawn;
      _faces.textContent = '';
      _elements[_PickLine.people] = [for (final account in people) _addFace(account)];
    }
    final at = _places[_PickLine.people] = _places[_PickLine.people]!.clamp(0, people.length - 1);
    final strip = Strip(
      count: people.length,
      step: _elements[_PickLine.people]!.first.offsetWidth,
      extent: _faces.clientWidth,
      focus: at,
    );
    _faces.style.transform = 'translateX(-${strip.offset}px)';
  }

  bool _isLocked(Account account) => account.pin != null && !_round.has(account) && !_proven.contains(account.id);

  web.HTMLElement _addFace(Account account) {
    final isChosen = _round.has(account);
    final face = add(_faces, isChosen ? 'pick-face chosen' : 'pick-face');
    final ring = add(face, 'pick-ring');
    _faceOf(app.platform, ring, account, app.accounts.addressesOf(account.serverId));
    add(ring, isChosen ? 'pick-mark glyph check' : 'pick-mark');
    _signed(face, 'pick-name type-small', _isLocked(account) ? 'lock' : null, account.userName);
    return face;
  }

  void _drawTools() {
    _buttons.textContent = '';
    final (:kind, :longest) = _round.wish.value;
    final isFilm = kind == PickKind.film;
    final tools = <_Option>[
      if (_state.hasOthers) _option(t('picks_others'), () => unawaited(_showOthers()), icon: 'refresh'),
      _option(
        isFilm ? t('picks_series') : t('picks_films'),
        () => _round.choose(kind: isFilm ? PickKind.series : PickKind.film),
        icon: isFilm ? 'series' : 'movie',
      ),
      _option(describeLongest(longest), _chooseLength, icon: 'schedule'),
    ];
    final more = tools.length - _tools.length;
    _tools = [for (final tool in tools) tool.choose];
    _elements[_PickLine.tools] = [for (final tool in tools) _signed(_buttons, 'button', tool.icon, tool.name)];
    // "Others" comes and goes before the two that stay. A highlight stays on the same one, and comes to the first.
    if (more != 0) _places[_PickLine.tools] = _line == _PickLine.tools ? max(0, _places[_PickLine.tools]! + more) : 0;
  }

  /// How long it may take for somebody, and for whom it counts.
  void _drawNotes() {
    _notes.textContent = '';
    final notes = [
      ?describeLeast(_round.time.value),
      if (_handful.isNotEmpty)
        describeCounting(
          _round.wish.value.kind,
          host: session.person,
          isUnnoted: session.isUnnoted.value,
          device: _picks.isElsewhere ? session.devices.current.value?.name : null,
        ),
    ];
    // Room for one of them is kept, so that nothing moves when it comes.
    for (final note in notes.isEmpty ? const ['\u00a0'] : notes) {
      add(_notes, '', note);
    }
  }

  void _drawPicks() {
    final classes = _page.root.classList..toggle('empty-picks', _isEmpty);
    final drawn = '${_state.phase} ${[for (final pick in _handful) pick.item.id].join(' ')}';
    if (_isEmpty) {
      _drawn = '';
      return _drawInstead();
    }
    if (drawn == _drawn) return;
    _drawn = drawn;
    _instead.textContent = '';
    _cards.textContent = '';
    final isWaiting = _state.phase == PickPhase.looking;
    final titles = Titles('', [
      for (final pick in _handful) pick.item,
      if (isWaiting) ...List.filled(handfulOfPicks, BaseItemDto.of()),
    ], waiting: isWaiting);
    final step = titles.width + size('cardGap');
    final cards = [
      for (final (index, item) in titles.items.indexed)
        _Card(session, _cards, titles, item, index, step)..load(session),
    ];
    if (!isWaiting) {
      for (final card in cards) {
        add(card.frame, 'pick-play glyph play');
      }
    }
    _elements[_PickLine.picks] = [for (final card in cards) card.root];
    // With everything larger there is no room for more than the names.
    classes.remove('named');
    classes.toggle('named', _words.clientHeight < size('pickWords'));
  }

  void _drawInstead() {
    _cards.textContent = '';
    _instead.textContent = '';
    final failure = _state.phase == PickPhase.failed ? _state.failure : null;
    final (:title, :about) = failure == null
        ? describeNoPicks(phase: _state.phase, wish: _round.wish.value, least: _round.time.value)
        : (title: problem(failure), about: null);
    final words = add(_instead, 'instead-words');
    add(words, 'type-title', title);
    if (about != null) add(words, 'instead-about type-body', about);
    // Whoever waited for something to choose from is on this now.
    _elements[_PickLine.picks] = [if (failure != null) add(add(_instead, 'instead-again'), 'button', t('try_again'))];
  }

  void _light() {
    if (_elements[_line]!.isEmpty) _line = _PickLine.people;
    final elements = _elements[_line]!;
    _places[_line] = _places[_line]!.clamp(0, elements.length - 1);
    _page.select(elements[_places[_line]!]);
    _tell();
  }

  /// What the highlight is on, or was on last, and its picture behind all of it.
  void _tell() {
    final shown = _shown;
    _backdrop.show(shown?.item.backdrop ?? shown?.item.wide);
    _words.classList.toggle('waiting', shown == null);
    if (shown == null) return;
    _write(_why, describeWhy(shown) ?? '');
    _heading.update(shown.item, session, facts: describePick(shown, now: session.platform.clock.now()));
  }

  void _press(Key key) {
    switch (key) {
      case Key.back:
        _leave();
      case Key.ok:
        _choose();
      case Key.left || Key.right:
        final at = _places[_line]! + (key == Key.left ? -1 : 1);
        if (at < 0 || at >= _elements[_line]!.length) return;
        _places[_line] = at;
        if (_line == _PickLine.people) _drawPeople();
        _light();
      case Key.up || Key.down:
        final by = key == Key.up ? -1 : 1;
        final lines = [
          for (final line in _PickLine.values)
            if (_elements[line]!.isNotEmpty) line,
        ];
        final next = lines.indexOf(_line) + by;
        if (next < 0) return _page.upToMusic();
        if (next >= lines.length) return;
        _line = lines[next];
        _light();
    }
  }

  void _choose() {
    switch (_line) {
      case _PickLine.people:
        unawaited(_toggle(_people[_places[_line]!]));
      case _PickLine.picks:
        _state.phase == PickPhase.failed ? unawaited(_round.look()) : _playShown();
      case _PickLine.tools:
        _tools[_places[_line]!]();
    }
  }

  Future<void> _toggle(Account account) async {
    if (account.id == _round.host.id) return app._sayPicks(t('picks_host', {'name': account.userName}));
    if (_round.has(account)) return _round.leave(account);
    final page = _page;
    final isThem = _proven.contains(account.id) || await app._isThem(page, account);
    if (!isThem || !page.root.isConnected) return;
    _proven.add(account.id);
    _round.add(account);
  }

  /// The page says by itself that they are on their way, and whoever does not wait for them goes on meanwhile.
  Future<void> _showOthers() async {
    try {
      final areOthers = await _round.showOthers();
      if (!areOthers && !_round.isClosed) app._sayPicks(t('picks_again'));
    } on Exception catch (error) {
      app.toasts.show(_explain(error));
    }
  }

  void _chooseLength() {
    final (:kind, :longest) = _round.wish.value;
    final lengths = [null, ...pickLengths[kind]!];
    final chosen = lengths.indexOf(longest);
    _Drawer(_page).ask(
      t('picks_length'),
      [for (final length in lengths) _option(describeLongest(length), () => _round.choose(longest: () => length))],
      chosen: {chosen},
      focus: chosen,
    );
  }

  void _playShown() {
    if (_shown case final pick?) unawaited(_play(pick));
  }

  Future<void> _play(Pick pick) async {
    if (session.isDirected) return app.othersFor(session).play(show, (_) => _begin(pick));
    final said = await _hold(_page, () => _picks.ask(_round, pick));
    if (said == null) return;
    final (:start, :begin) = said;
    if (begin == null) return _explainStart(start, pick);
    // A channel that was on below ends as its page goes, and must not take this with it.
    final watch = app._screen(session, () {
      session.watched();
      show();
    });
    watch.start((_) => begin());
  }

  void _explainStart(PickStart start, Pick pick) {
    switch (start) {
      case PickStart.notForAll:
        app._sayPicks(t('picks_not_for_all'));
        _round.drop(pick);
      case PickStart.over:
        app._sayPicks(t('picks_gone'));
        unawaited(_round.look());
      case PickStart.begun || PickStart.givenUp:
        break;
    }
  }

  /// On another device nobody waits for it here.
  Future<bool> _begin(Pick pick) async {
    try {
      final start = await _picks.play(_round, pick);
      _explainStart(start, pick);
      return start == PickStart.begun;
    } on Exception catch (error) {
      app._sayPicks(_explain(error));
      return false;
    }
  }

  /// What plays from there is what is offered here, which may be another version of it.
  void _openMenu() {
    if (_shown case final pick?) {
      app.itemMenu(session, pick.item, show, onChange: _draw, onPlay: () => unawaited(_play(pick)));
    }
  }
}
