part of 'pages.dart';

/// Trying one thing at a time. The newest one counts.
mixin _Trying {
  Page get page;
  int _tries = 0;
  bool isBusy = false;

  /// What came of it stands on the page. Nothing while it is [isBusy], or when it went well.
  void showTry(String problem);

  /// Returns whether that went well, and nothing newer has taken its place since.
  Future<bool> attempt(Future<void> Function() work, {String Function(Object) describe = problem}) async {
    final number = ++_tries;
    bool isNewest() => number == _tries;
    isBusy = true;
    showTry('');
    var result = '';
    try {
      await work();
      return isNewest();
    } on Object catch (error) {
      result = describe(error);
      return false;
    } finally {
      if (isNewest()) {
        isBusy = false;
        if (page.root.isConnected) showTry(result);
      }
    }
  }
}

/// Where somebody new comes from: the servers of those who are here, and the address of any other. ConnectScreen in the
/// client. This page cannot look around at home, so it says nothing of what it found there.
class _ServerChoice with _Trying {
  _ServerChoice(this.app, Action back, {String typed = '', int at = 0})
    : _typed = typed,
      page = app.open('address', back) {
    final known = {for (final account in app.accounts.all.value) account.serverId: account}.values;
    add(page.root, 'heading', t('connect_title'));
    final columns = add(page.root, 'door-columns');
    _PhoneEntry(this, columns);
    final side = add(columns, 'door-side');
    _status = add(side, 'door-status type-body');
    _list = _OptionList(page, side)
      ..fill([
        for (final account in known)
          _option(
            account.serverName,
            () => unawaited(app._signInOnServerOf(account, again)),
            detail: '${app.accounts.addressesOf(account.serverId)!.address}',
            icon: 'server',
          ),
        _option(t('connect_enter_address'), _type, detail: t('server_address_hint'), icon: 'add'),
      ], focus: at);
    page.press = (key) => key == Key.back ? page.back() : _list.use(key);
  }

  final App app;
  @override
  final Page page;
  late final web.HTMLElement _status;
  late final _OptionList _list;
  String _typed;

  /// A phone goes on with this page, whatever somebody was doing over it.
  void clear() {
    while (page.root.isConnected && app.current != page) {
      app.current!.back();
    }
  }

  /// Comes back to this page.
  void again() => _ServerChoice(app, page.back, typed: _typed, at: _list.at);

  @override
  void showTry(String problem) {
    _status
      ..classList.toggle('failed', problem.isNotEmpty)
      ..textContent = isBusy ? t('connecting') : problem;
    if (isBusy) waiting(_status);
  }

  Future<void> _type() async {
    final typed = await _enterAddress(page, initial: _typed);
    if (typed != null && typed.isNotEmpty) await connect(typed);
  }

  /// The [phone] is where somebody has typed the address. It goes on to where the server lets this TV in.
  Future<void> connect(String address, {EntryPage? phone}) async {
    _typed = address;
    late final ServerInfo server;
    final isThere = await attempt(() async => server = await app.platform.connector.connect(address));
    // Somebody may be typing another address by now.
    if (isThere && page.active) app.signIn(server, again, phone: phone);
  }
}
