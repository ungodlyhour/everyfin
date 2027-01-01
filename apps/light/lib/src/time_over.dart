part of 'pages.dart';

/// Stands over [_below] as soon as what plays there waits for more time, and goes on from there once somebody has given
/// some: TimeOver in the client.
class _TimeOver {
  _TimeOver(this._below, this._session) {
    _stops = [
      _session.player.state.listen((_) => _look()),
      _session.playback.state.listen((_) => _look()),
      _session.time.today.listen((_) => _look()),
    ];
  }

  final Page _below;
  final Session _session;
  late final List<Action> _stops;
  Page? _page;
  web.HTMLElement? _box;
  _WhileSeen? _next;

  /// Who can give more right here. Nobody until the server has said so.
  List<Account> _parents = const [];
  List<_Step> _steps = const [];
  List<web.HTMLElement> _buttons = const [];
  int _at = 0;

  App get _app => _below.app;
  bool get _isOver => _session.time.today.value?.isOver ?? false;

  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    _next?.stop();
  }

  /// Nothing plays below it any more, and the page there stays.
  void end() {
    final page = _page;
    _page = null;
    page?.whenInFront(page.back);
  }

  void _look() {
    final waits = _session.player.waitsForTime;
    if (waits == null) return _close();
    _page == null ? _below.whenInFront(_open) : _draw(waits);
  }

  void _close() {
    final page = _page;
    if (page == null) return;
    if (_app.current != page) return page.whenInFront(_look);
    _page = null;
    _next?.stop();
    page.back();
  }

  void _open() {
    final waits = _session.player.waitsForTime;
    if (_page != null || waits == null) return;
    final page = _page = _overlay(_below, 'time-over covering')
      ..behind = _below
      ..press = _press
      ..control = _control;
    _box = add(page.root, 'over-words');
    _at = 0;
    _draw(waits);
    // The next day begins without a word from the server.
    _next = _WhileSeen(page, every: () => programmeTick, onTurn: () => unawaited(_session.time.ask()));
    unawaited(_findParents(page));
  }

  Future<void> _findParents(Page page) async {
    final parents = await findParents(
      _session.account,
      _app.accounts.all.value,
      clientOf: _app.platform.clientOf,
      logger: _app.platform.log,
    );
    if (_page != page || parents.isEmpty) return;
    _parents = parents;
    _look();
  }

  void _draw(({BaseItemDto item, bool isLeftHalfway}) waits) {
    final (:item, :isLeftHalfway) = waits;
    final today = _session.time.today.value;
    final name = _session.person.userName;
    final next = _isOver ? describeNextTime(today!, now: _app.platform.clock.now()) : null;
    final (:title, :detail) = captionAnywhere(item);
    final heading = _isOver ? t('time_over', {'name': name}) : t('time_more', {'name': name});
    final about = _isOver ? [?next, if (isLeftHalfway) t('time_waits')].join(' ') : describeToday(today) ?? '';
    final before = _steps.length;
    _steps = [
      if (!_isOver) (label: t('keep_watching'), icon: 'play', choose: () => unawaited(_session.player.unpause())),
      if (_isOver && _parents.isNotEmpty)
        (label: t('child_more', {'minutes': timeGift}), icon: 'timer', choose: () => unawaited(_askForMore())),
      (label: t('back'), icon: null, choose: _leave),
    ];
    // Whoever waits for more finds the highlight on what it is for.
    if (_steps.length != before) _at = 0;
    _page!.root.classList.toggle('asleep', _isOver);
    final box = _box!;
    // It hears each minute how it stands, and that is mostly the same. The picture would be decoded anew.
    _fill(box, [item.id, heading, about, for (final (:label, icon: _, choose: _) in _steps) label].join('\n'), () {
      add(box, 'type-display', heading);
      add(box, 'type-body', about);
      _addCover(box, _session, item.wide, 'movie', width: widthOf('overPicture'), height: heightOf('overPicture'));
      add(box, 'over-name type-label', title);
      if (detail != null) add(box, 'over-name type-small', detail);
      final line = add(box, 'answers');
      _buttons = [for (final (:label, :icon, choose: _) in _steps) _signed(line, 'button', icon, label)];
    });
    _page!.select(_buttons[_at]);
  }

  /// What is over ends below this as it does everywhere.
  void _leave() => unawaited(_session.stop());

  void _press(Key key) {
    _session.player.noteActivity();
    switch (key) {
      case Key.back:
        _leave();
      case Key.ok:
        _steps[_at].choose();
      case Key.left || Key.right:
        _at = (_at + (key == Key.left ? -1 : 1)).clamp(0, _steps.length - 1);
        _page!.select(_buttons[_at]);
      case _:
        break;
    }
  }

  void _control(ControlRequest request) {
    if (request case ControlPress(button: ControlButton.stop)) return _leave();
    if (request.isPlay && !_isOver) unawaited(_session.player.unpause());
  }

  /// Has one of the parents give more time for today, once their PIN says that it is them.
  Future<void> _askForMore() async {
    final page = _page!;
    final parent = await _chooseParent(page);
    if (parent == null || !await _app._isThem(page, parent)) return;
    final children = _app.platform.childrenWith(_app.platform.clientOf(parent));
    if (!await _attempt(page, () => children.give(_session.account.userId, timeGift))) return;
    await _session.time.ask();
  }

  Future<Account?> _chooseParent(Page page) async {
    if (_parents.length == 1) return _parents.single;
    final answer = Completer<Account?>();
    final drawer = _Drawer(page, style: 'who');
    drawer.ask(
      t('child_more', {'minutes': timeGift}),
      [
        for (final parent in _parents)
          _option(
            parent.userName,
            () => answer.complete(parent),
            picture: (row) => _faceOf(_app.platform, row, parent, _app.accounts.addressesOf(parent.serverId)),
          ),
      ],
      onBack: () {
        drawer.closed();
        answer.complete(null);
      },
    );
    return answer.future;
  }
}
