part of 'pages.dart';

/// The code beside the servers, as on the ConnectScreen of the client. Nothing at home can come to this app by
/// itself, so every phone reaches it by way of our meeting point.
class _PhoneEntry {
  _PhoneEntry(this._choice, web.Element parent) {
    final root = add(parent, 'phone-entry');
    add(root, 'type-heading', t('entry_title'));
    final help = add(root, 'help');
    _picture = add(help, 'qr', null, 'canvas') as web.HTMLCanvasElement;
    _help = add(help, 'instructions type-body', t('entry_help', {'app': appName}));
    _pair = add(help, 'pair');
    _number = add(_pair, 'type-code');
    _advice = add(_pair, 'type-body');
    _compare(null);
    final stop = _wait.code.listen(_show);
    final stopComparing = _wait.visitor.listen(_compare);
    final stopLooking = _wait.hasWay.listen((hasWay) => _hasRoom = hasWay);
    final stopReading = app.saver.idle.leaveTime(readingLimit);
    _page.leave = () {
      _isGone = true;
      stopReading();
      stop();
      stopComparing();
      stopLooking();
      _wait.stop();
      _typed?.stop();
      _signIn?.cancel();
    };
    _page.onHide = _wait.stop;
    _page.onShow = _start;
    _hasRoom = true;
    unawaited(_start());
  }

  final _ServerChoice _choice;
  App get app => _choice.app;
  Page get _page => _choice.page;
  late final web.HTMLCanvasElement _picture;
  late final web.HTMLElement _help, _pair, _number, _advice;
  bool _isGone = false, _isEntering = false;
  SignIn? _signIn;

  /// Where the address was typed, the key that this TV shares with it, and whether no server was there. It hears so with the
  /// next code.
  EntryPage? _typed;
  LetterKey? _friend;
  bool _isPageWrong = false;

  late final _wait = EntryWait(
    deviceId: app.platform.deviceId,
    device: t('device_on_tv'),
    boxes: null,
    meeting: const WebSocketConnector(),
    logger: app.platform.log,
    now: app.platform.clock.steadyNow,
    onAnswer: (word, key) => unawaited(_enter(word, key)),
    onOutdated: () => _notice(_page, t('entry_outdated_phone', {'app': appName})),
  );

  /// There is room for a code until it is clear that there is none.
  set _hasRoom(bool hasRoom) => _page.root.classList.toggle('without-code', !hasRoom);

  void _show(EntryCode? code) {
    _picture.concealed = code == null;
    if (code == null) return;
    _hasRoom = paintCode(_picture, '${code.getAddress()}');
    if (_isPageWrong) _typed?.askAgain(code.key);
    _isPageWrong = false;
  }

  /// The number stands beside the code, which is still good for another phone.
  void _compare(EntryVisitor? visitor) {
    _help.concealed = visitor != null;
    _pair.concealed = visitor == null;
    if (visitor == null) return;
    // Somebody stands before this with a phone, and has to read it.
    app.saver.touch();
    _number.textContent = visitor.number;
    _advice.textContent = visitor.isSure ? t('entry_go_on') : t('entry_compare');
  }

  /// Only while somebody can read the code.
  Future<void> _start() async {
    if (_isGone || _isEntering || app.away) return;
    await _wait.start(friend: _isPageWrong ? _friend : null);
  }

  /// A code is good for one answer. Whoever stays on this page gets another one.
  Future<void> _enter(EntryWord word, LetterKey key) async {
    _isEntering = true;
    _choice.clear();
    _typed?.stop();
    _typed = null;
    _friend = key;
    switch (word) {
      case EntryAddress(:final address):
        await _choice.connect(address, phone: _typed = EntryPage(key, boxes: const WebLetterBoxes()));
        _isPageWrong = true;
      case EntryAnswer():
        await _letIn(word);
      case _:
        break;
    }
    _isEntering = false;
    unawaited(_start());
  }

  /// Lets in those whom a phone has said yes to, or asks at their server who is there.
  Future<void> _letIn(EntryAnswer answer) async {
    // Somebody can be on another page by then, or be typing an address over this one.
    void say(String title, {String? detail}) => _page.whenInFront(() => _inform(_page, title, detail: detail));
    ServerInfo? server;
    ({Account? watcher, bool isComplete})? result;
    final isDone = await _choice.attempt(
      () async {
        server = await app.platform.connector.findByAnswer(answer.addresses, id: answer.serverId);
        if (server case final server? when answer.secrets.isNotEmpty && !_isGone) {
          result = await (_signIn = app.platform.signIn(server)).withSecrets(answer.secrets);
        }
      },
      describe: (error) {
        server == null ? say(problem(error)) : say(t('guests_none_in'), detail: problem(error));
        return '';
      },
    );
    if (_isGone) return app.renewSession();
    if (!isDone) return;
    switch ((server, result)) {
      case (null, _):
        say(t('error_server_unreachable'));
      case (_, final result?):
        if (!result.isComplete) app._news.add(t('guests_some_in'));
        app.signedIn();
      case (final server?, null) when answer.secrets.isEmpty:
        app.signIn(server, _choice.again);
      case _:
        say(t('guests_none_in'));
    }
  }
}
