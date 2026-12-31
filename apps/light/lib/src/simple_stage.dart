part of 'pages.dart';

extension SimpleFollowing on App {
  /// Has a helper's changes reach this person. The server is only listened to once they can have one.
  void follow(Session session) => session.follower.start(
    ({required onShow, required onHide}) => _SimpleStage(this, session, onShow: onShow, onHide: onHide),
  );
}

/// The app around the six places, for what a helper asks of it: SimpleScreen in the client.
class _SimpleStage implements SimpleStage {
  _SimpleStage(this._app, this._session, {required Action onShow, required Action onHide}) {
    _stop = _session.isHidden.listen((isHidden) {
      if (isHidden) {
        unawaited(_session.events.close());
        onHide();
      } else {
        _session.events.open();
        onShow();
      }
    });
    if (isInSight) _session.events.open();
  }

  final App _app;
  final Session _session;
  late final Action _stop;

  @override
  bool get isInSight => !_session.hidden;

  /// These ask who is there, or let somebody else in.
  static const _asking = {'people', 'pin', 'approval', 'address', 'sign-in', 'login-list', 'quick', 'remove-person'};

  @override
  Object? get viewer {
    final page = _app.current;
    if (page == null || _app.session != _session) return null;
    final isAsking = _asking.contains(page.root.classList.item(0)) || page.root.querySelector('.people, .who') != null;
    return isAsking ? null : _session;
  }

  @override
  bool get isBusy => _session.isAnythingOn || _session.platform.presses.isOn;

  @override
  void changePage({required bool isSimple}) {
    if (!isSimple) _session.board.page = null;
    _app.first(_session);
  }

  @override
  void renew() => _session.board.renew();

  @override
  bool canOpen(SimplePlace place) => _app.canOpenPlace(place);

  @override
  Future<void> open(SimplePlace place) async {
    _app.saver.touch();
    _app.music?.wake();
    await _app.startPlace(_session, place, _app.startAgain);
  }

  @override
  void dispose() {
    _stop();
    unawaited(_session.events.close());
  }
}

/// The others who can take over here: choosePerson in the client.
class _WhoElse extends _Options {
  _WhoElse(this.app, this.session, Page page) : super(page, 'library-options who');

  final App app;
  final Session session;
  late final _others = [
    for (final account in app.accounts.all.value)
      if (account.id != session.account.id) account,
  ];
  late void Function(Key) _before;

  void ask(Action back) {
    final options = [
      for (final account in _others)
        _option(
          account.userName,
          () => app._switchTo(account, back),
          detail: account.isSignedOut ? t('signed_out') : account.serverName,
        ),
      _option(
        t('add_person'),
        () => app.address(back, '${app.accounts.addressesOf(session.account.serverId)!.address}'),
        icon: 'add',
      ),
      _option(t('manage_people'), () => app.people(back), icon: 'person'),
    ];
    _before = page.press;
    page.press = press;
    show(session.account.userName, [
      for (final option in options) (name: option.name, on: false, choose: option.choose),
    ], look: (index) => options[index]);
  }

  @override
  void select(int index) {
    super.select(index);
    for (final (index, account) in _others.indexed) {
      if (!lines.has(index) || lines[index].querySelector('.avatar') != null) continue;
      final face = add(lines[index], 'avatar')
        ..setAttribute('data-initial', String.fromCharCodes(account.userName.runes.take(1)));
      face.style.background =
          'var(--people-${account.id.codeUnits.fold(0, (sum, unit) => sum + unit) % size('tones')})';
      final route = app.accounts.addressesOf(account.serverId);
      if (route != null && account.imageTag != null) {
        _portrait(face, app.platform.client(route), account.userId, account.imageTag!);
      }
      lines[index].insertBefore(face, lines[index].firstChild);
    }
  }

  @override
  void closed() {
    page.press = _before;
    page.whenBrowsing?.call();
  }
}
