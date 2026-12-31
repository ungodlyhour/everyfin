part of 'pages.dart';

extension SimpleHomePage on App {
  /// The first page of this person: the six places for somebody who was set up so.
  void first(Session session) {
    if (!session.usesSimpleHome) {
      simpleStart = null;
      return home(session);
    }
    places = null;
    if (simpleStart?.session != session) {
      simpleStart = _SimpleStart(this, session);
      session.returnLeft();
    }
    simpleStart!.show();
  }

  void startAgain() {
    if (session case final active?) first(active);
  }

  /// Pictures and books need a page to look at.
  bool canOpenPlace(SimplePlace place) => switch (place.action) {
    SimpleAction.photos => LightPlatform.looks.contains(BaseItemKind.photoAlbum),
    SimpleAction.book => LightPlatform.looks.contains(BaseItemKind.book),
    _ => true,
  };

  /// Starts what a place holds, and says why if that did not work. Returns whether it did.
  Future<bool> startPlace(Session session, SimplePlace place, Action back) async =>
      canOpenPlace(place) ? startTitle(session, place.start!, back, from: place.position) : _refuse();

  bool _refuse() {
    _notice(current!, t('cast_impossible', {'name': appName}));
    return false;
  }

  /// Starts exactly the item that was shown: startTitle in the client. Only pictures and books have a page before that.
  Future<bool> startTitle(Session session, BaseItemDto item, Action back, {Duration? from}) async {
    if (LightPlatform.looks.contains(item.type)) {
      title(session, item, back);
      return true;
    }
    if (item.type == BaseItemKind.photoAlbum || item.type == BaseItemKind.book) return _refuse();
    if (!session.profile.canPlayMedia) {
      _notice(current!, t('error_not_allowed'));
      return false;
    }
    if (item.isTvChannel) {
      _LivePage(open('live-tv', back), session, fromCard: true).tune(item);
      return true;
    }
    if (item.isMusic) {
      music ??= MusicStrip(this, session);
      return session.listening.play(item);
    }
    if (item.isVideo) {
      watch(session, item, back, position: from ?? (item.isPlayed ? Duration.zero : item.resumePosition));
      return true;
    }
    if (!item.canPlay) return false;
    return _startAll(session, Lineups(client: session.client, library: session.library).of(item), back);
  }

  /// Once the server has said what is in it, unless somebody has gone on to something else by then.
  Future<bool> _startAll(Session session, Future<Lineup> request, Action back) async {
    final page = current;
    final asked = session.player.ask();
    final lineup = await request;
    if (page != current || asked != session.player.asked.value) return false;
    if (lineup.items.isEmpty) {
      _notice(page!, t('nothing_to_play'));
      return false;
    }
    watchAll(session, lineup, back, shuffle: false);
    return true;
  }
}

/// Owns the six places for as long as they are the first page: SimpleStart in the client.
class _SimpleStart {
  _SimpleStart(this.app, this.session);

  final App app;
  final Session session;
  final _spot = _Spot();
  late Page _page;
  _SixPlaces? _six;
  _LargeFailure? _failure;
  web.HTMLElement? _waiting;
  Timer? _minute;
  late EveryMinute _clock;
  bool _isUp = false;
  SimpleBoard get _board => session.board;

  /// Not behind a menu or a question.
  bool get _isInFront => _page.active && _page.press == _press && !session.hidden;

  void show() {
    final page = _page = app.open('simple', app.askExit);
    page
      ..press = _press
      ..onDigit = _digit
      ..onShow = () {
        _clock.run();
        _board.renew();
      }
      ..whenBrowsing = () {
        _light();
        _board.comeBack();
        _draw();
      }
      ..leave = _leave;
    _board.open(isInFront: () => _isInFront, onChange: _onChange);
    _draw();
    _board.renew();
    _minute = Timer.periodic(const Duration(minutes: 1), (_) => _board.renew());
    _clock = EveryMinute(session.platform.clock, () => _six?.tick());
  }

  void _leave() {
    _minute?.cancel();
    _clock.stop();
    _board.close();
    _clear();
  }

  void _clear() {
    _six?.remove();
    _failure?.root.remove();
    _waiting?.remove();
    _six = null;
    _failure = null;
    _waiting = null;
  }

  void _onChange() {
    _draw();
    // The person's last choices are already here. Look for newer ones once there is something to see.
    if (_isUp || !_board.isAnswered) return;
    _isUp = true;
    unawaited(session.syncSettings());
  }

  void _draw() {
    final shown = _board.shown;
    final failure = _board.failure;
    if (failure != null && shown?.isConfirmed != true) {
      // Whatever is in front of it has the highlight. What is new comes once that has gone.
      if (_failure != null && !_isInFront) return;
      if (_failure == null) _clear();
      (_failure ??= _LargeFailure(_page, session, _board.renew)).draw(failure);
    } else if (shown == null) {
      if (_waiting != null) return;
      _clear();
      logo(_waiting = add(_page.root, 'loading'));
    } else {
      if (_six == null) _clear();
      (_six ??= _SixPlaces(_page, session, _spot, onSelect: _open)).draw(shown);
    }
    if (_isInFront) _light();
  }

  void _light() {
    _failure?.buttons.enter();
    _six?.light();
  }

  void _press(Key key) {
    if (key == Key.back) return _page.back();
    if (_failure case final failure?) {
      if (!failure.buttons.press(key) && key == Key.up) _page.upToMusic();
      return;
    }
    _six?.press(key);
  }

  void _digit(String digit) {
    final number = int.tryParse(digit);
    if (number == null || number > 6 || !_isInFront) return;
    _six?.select(number);
  }

  Future<void> _open(int number) async {
    if (number == _Spot.greeting) return _WhoElse(app, session, _page).ask(app.startAgain);
    final shown = _board.shown!;
    if (shown.action(number) == SimpleAction.everythingElse) return app.everything(session, app.startAgain);
    try {
      if (await app.startPlace(session, shown.place(number), app.startAgain)) {
        await _board.noteOpened(shown, number);
      }
    } on Exception catch (error) {
      if (app.session == session) _notice(app.current!, _explain(error));
    }
  }
}

/// Why there is nothing to show, with large buttons for what helps: ErrorPanel in the client.
class _LargeFailure {
  _LargeFailure(this._page, this._session, this._retry) : root = add(_page.root, 'large-failure') {
    add(root, 'glyph error');
  }

  final Page _page;
  final Session _session;
  final Action _retry;
  final web.HTMLElement root;
  late final _words = add(root, 'type-heading');
  late final buttons = _LargeButtons(_page, root);

  /// Another attempt has failed as well. The highlight stays on the same button.
  void draw(Exception about) {
    final app = _page.app;
    final reason = _describe(about);
    _write(_words, reason);
    buttons.draw([
      _large(t('try_again'), _retry),
      if (about case ServerUnreachable() || RequestRejected(isUnauthorized: true))
        _large(t('server_find'), () => app.findServer(_session, app.startAgain), icon: 'search'),
      _large(t('switch_person'), () => app.people(app.startAgain, over: _page), icon: 'switchPerson'),
      if (reason == t('error_unexpected'))
        _large(
          t('report_send'),
          () => app.load(_session.report, (file) {
            app._tell(file == null ? t('report_refused') : t('report_sent'), app.startAgain);
          }, app.startAgain),
        ),
    ]);
  }

  /// The server refuses everything outside the hours that somebody may use it.
  static String _describe(Exception failure) =>
      failure is RequestRejected && failure.statusCode == 403 ? t('error_refused') : problem(failure);
}
