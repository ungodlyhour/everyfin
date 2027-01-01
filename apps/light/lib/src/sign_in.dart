part of 'pages.dart';

/// Signing in on a [server]: SignInScreen in the client. A number for another device comes first, because typing a password
/// with a remote is miserable.
class _SignInPage with _Trying {
  _SignInPage(this.app, this.server, Action back, {Account? person, EntryPage? phone})
    : _phone = phone,
      page = app.open('sign-in', back) {
    _offer = SignInOffer(
      server,
      client: app.platform.client(_route),
      accounts: app.accounts,
      logger: app.platform.log,
      person: person,
    );
    add(page.root, 'heading', t('sign_in_title', {'server': server.name}));
    final columns = add(page.root, 'door-columns');
    _code = add(columns, 'door-code');
    final side = add(columns, 'door-side');
    _title = add(side, 'door-title type-heading');
    _message = add(side, 'door-message type-body');
    _list = _OptionList(page, side);
    _notice = add(page.root, 'door-notice type-small');
    final stopReading = app.saver.idle.leaveTime(readingLimit);
    page
      ..press = _press
      ..leave = (() {
        stopReading();
        for (final stop in _stops) {
          stop();
        }
        _letsIn.cancel();
        _entry?.cancel();
        _phone?.stop();
      });
    _people = [?_offer.returning];
    _draw();
    unawaited(_startCode());
    unawaited(_loadPeople());
    unawaited(_loadNotice());
  }

  final App app;
  final ServerInfo server;
  @override
  final Page page;

  /// Where somebody has typed the address. It goes on to the server once there is a number.
  final EntryPage? _phone;
  late final _route = OneAddress(server.baseUrl);
  late final SignInOffer _offer;
  late final web.HTMLElement _code, _title, _message, _notice;
  late final _OptionList _list;
  late final _letsIn = _offer.newSignIn();
  late final _quickConnect = _letsIn.quickConnect(
    places: placesInCode,
    onLate: (account) => app.toasts.show(t('guests_late', {'name': account.userName}), icon: 'check', subject: 'guest'),
  );
  final _stops = <Action>[];

  /// The password that is on its way.
  SignIn? _entry;
  late List<UserDto> _people;
  bool _hasCode = true;
  web.HTMLElement? _goOn;

  bool get _isThere => page.root.isConnected;

  Future<void> _startCode() async {
    _drawCode();
    final hasCode = await _offer.hasCode();
    if (!_isThere) return;
    if (!hasCode) return _leaveOutCode();
    _stops.addAll([
      _quickConnect.code.listen((_) => _drawCode()),
      _quickConnect.codes.listen((_) => _drawCode()),
      _quickConnect.arrived.listen((_) => _drawCode()),
    ]);
    _drawCode();
    try {
      final account = await _quickConnect.run();
      account == null ? app.renewSession() : app.signedIn();
    } on Exception catch (error, stack) {
      app.platform.log.error('Quick Connect failed', error, stack);
      if (_isThere) _leaveOutCode();
    }
  }

  void _leaveOutCode() {
    _hasCode = false;
    _code.textContent = '';
    page.root.classList.add('without-code');
    _goOn = null;
    _list.isLit = true;
    _draw();
  }

  Future<void> _loadPeople() async {
    final people = await _offer.getPeople();
    if (people == null || !_isThere) return;
    _people = people;
    _draw();
  }

  Future<void> _loadNotice() async {
    final notice = await _offer.getNotice();
    if (notice.isEmpty || !_isThere) return;
    _notice.textContent = notice;
    _draw();
    _shrink();
  }

  /// The list, and what stands above it.
  void _draw() {
    _title.textContent = _hasCode ? t('sign_in_choose_person') : t('sign_in_with_password');
    if (isBusy) waiting(_title);
    _list.fill([
      for (final person in _people)
        _option(
          person.name ?? '',
          () => unawaited(_signInAs(person)),
          picture: (row) => _faceOf(app.platform, row, _offer.accountOf(person), _route),
        ),
      _option(t('another_person'), () => unawaited(_signInAs(null)), icon: 'add'),
      _option(t('password_forgotten'), () => unawaited(_startOver()), icon: 'password'),
    ]);
  }

  @override
  void showTry(String problem) {
    _message.textContent = problem;
    _draw();
  }

  void _drawCode() {
    _code.textContent = '';
    if (_quickConnect.arrived.value.isNotEmpty) return _drawArrivals();
    add(_code, 'type-heading', t('sign_in_code_title'));
    final code = _quickConnect.code.value;
    if (code == null) {
      waiting(_code);
      return;
    }

    add(_code, 'type-code', groupCode(code));
    final help = add(_code, 'door-help');
    final picture = add(help, 'qr', null, 'canvas') as web.HTMLCanvasElement;
    final words = add(help, 'type-body', t('sign_in_code_help', {'app': appName, 'action': t('sign_in_tv')}));
    final codes = _quickConnect.codes.value;
    picture.concealed = codes.isEmpty;
    if (codes.isNotEmpty) {
      final wish = DeviceRequest.of(server, codes: codes, device: t('device_on_tv'));
      if (!_isLed) _phone?.leadOn(wish);
      _isLed = true;
      if (!paintCode(picture, '${wish.getAddress()}')) {
        picture.remove();
        words.textContent = t('sign_in_code_number');
      }
    }
    _shrink();
  }

  bool _isLed = false;

  /// Who was let in so far, while others may still come. Whatever was in use has nothing more to do.
  void _drawArrivals() {
    add(_code, 'type-heading', t('guests_arrived'));
    final guests = add(_code, 'guests');
    for (final account in _quickConnect.arrived.value) {
      final guest = add(guests, 'guest');
      _faceOf(app.platform, guest, account, _route);
      add(guest, 'type-label', account.userName);
    }
    // The remote goes there with the first of them. Whoever has left it since stays where they are.
    if (_goOn == null) _list.isLit = false;
    _goOn = add(_code, 'button', t('continue'));
    if (!_list.isLit) page.select(_goOn);
    _shrink();
  }

  /// Everything in the column is in sight, and so smaller where it has no room.
  void _shrink() {
    final part = _code.querySelector('.door-help, .guests') as web.HTMLElement?;
    if (part == null) return;
    final below = _goOn == null ? 0 : _goOn!.offsetTop + _goOn!.offsetHeight - part.offsetTop - part.offsetHeight;
    final room = _code.clientHeight - part.offsetTop - below;
    // Each guest has some space beside them, also the last.
    final width = part.offsetWidth - (_goOn == null ? 0 : size('guestSpace'));
    final share = [1, room / part.offsetHeight, _code.clientWidth / width].reduce(min);
    part.style.transform = 'scale($share)';
    if (_goOn case final button?) {
      button.style.transform = 'translateY(${((share - 1) * part.offsetHeight).round()}px)';
    }
  }

  Future<void> _signInAs(UserDto? person) async {
    if (isBusy) return;
    final name = person?.name ?? await _enterText(page, t('username'));
    if (name == null || name.isEmpty) return;
    final password = person?.hasPassword == false ? '' : await _askPassword(page, name);
    if (password != null) await _enter(name, password);
  }

  Future<void> _enter(String name, String password) => attempt(
    () async {
      final entry = _entry = _offer.newSignIn();
      final account = await entry.withPassword(username: name, password: password);
      account == null ? app.renewSession() : app.signedIn();
    },
    describe: (error) => switch (error) {
      RequestRejected(isUnauthorized: true) => t('sign_in_error_password'),
      RequestRejected(statusCode: 403) => t('sign_in_error_refused'),
      _ => problem(error),
    },
  );

  /// Without their password.
  Future<void> _startOver() async {
    final name = await _enterText(page, t('username'), initial: _offer.person?.userName ?? '');
    if (name == null || name.isEmpty) return;
    final start = await _holdFor(page, () => _letsIn.forgotPassword(name));
    switch ((start?.value, start?.error)) {
      case (null, null):
        return;
      // Beside the lines for a password it would read as if nobody could sign in with one.
      case (_, RequestRejected(statusCode: 403)):
        _inform(page, t('error_server_forbids'), detail: t('reset_ask'));
      case (_, final error?):
        showTry(problem(error));
      case (ForgotPasswordResult(action: ForgotPasswordAction.pinCode, :final pinFile), _):
        if (await _redeem(pinFile ?? '') case final password?) await _enter(name, password);
      case (ForgotPasswordResult(action: ForgotPasswordAction.inNetworkRequired), _):
        _inform(page, t('reset_at_home'));
      case _:
        _inform(page, t('reset_ask'), detail: t('reset_ask_detail'));
    }
  }

  /// Whoever runs the server finds a PIN in a [file]. That is the password from then on.
  Future<String?> _redeem(String file) async {
    var detail = t('reset_pin_detail', {'file': file});
    while (true) {
      final typed = await _enterText(page, t('reset_pin'), detail: detail);
      if (typed == null) return null;
      final answer = await _holdFor(page, () => _letsIn.redeemPin(typed));
      if (answer?.error case final error?) showTry(problem(error));
      if (answer == null || answer.error != null) return null;
      if (answer.value case final password?) {
        final title = t('reset_done', {'password': password});
        await _answer<void>(page, title, detail: t('reset_done_detail'), answers: [(t('ok'), null)]);
        return password;
      }
      detail = t('reset_pin_wrong', {'file': file});
    }
  }

  void _press(Key key) {
    if (key == Key.back) return page.back();
    if (_list.isLit) {
      if (key != Key.left || _goOn == null) return _list.use(key);
      _list.isLit = false;
      return page.select(_goOn);
    }
    if (key == Key.ok) return _quickConnect.goOn();
    if (key == Key.right) _list.light();
  }
}

Future<String?> _askPassword(Page page, String name) =>
    _enterText(page, t('password', {'name': name}), detail: t('password_none'), isSecret: true);

/// Somebody, by their picture or the first letter of their name. The [route] leads to their server, where nobody may be signed
/// in yet.
web.HTMLElement _faceOf(LightPlatform platform, web.Element parent, Account person, ServerRoute? route) {
  final face = add(parent, 'avatar')
    ..setAttribute('data-initial', String.fromCharCodes(person.userName.runes.take(1)).toUpperCase())
    ..style.background = toneOf(person.id);
  if (person.imageTag case final tag? when route != null) {
    _portrait(platform, face, platform.client(route), person.userId, tag);
  }
  return face;
}
