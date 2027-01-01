part of 'pages.dart';

/// Playing on another device: openDevices and playOnDevice in the client. What is sent there is controlled on a page of its
/// own, which comes over whatever somebody is doing here.
class _OtherDevices {
  _OtherDevices(this.app, this.session) {
    devices.started.listen((_) => control());
    devices.notices.listen((notice) => _tell(_describe(notice)));
    devices.current.listen((remote) => remote == null ? _controls?.close() : null);
  }

  final App app;
  final Session session;
  _RemoteControls? _controls;

  /// How the page came here that somebody sent something from, if it is still that one.
  ({Page page, Action back})? _origin;

  RemoteDevices get devices => session.devices;
  String? get chosen => devices.current.value?.name;

  /// Lets somebody choose where everything plays from now on.
  Future<void> open() async {
    if (!await _choose(null)) return;
    final remote = devices.current.value;
    if (remote == null) return;
    // With nothing on there yet, the next step is to find something to play here.
    remote.item == null ? _tell(t('device_chosen', {'name': remote.name})) : control();
  }

  /// Plays [item] on a device to be chosen, as does everything after it. What plays here already moves there with its queue,
  /// from where it is.
  Future<void> send(BaseItemDto item, Action back, {Action? onPlay}) async {
    if (session.hasPlayer && session.player.state.value.item?.id == item.id) return open();
    _origin = (page: app.current!, back: back);
    await _choose(Instead(item, () async => onPlay == null ? app.playCard(session, item, back) : onPlay()));
  }

  /// Returns whether anything came of it.
  Future<bool> _choose(Instead? instead) {
    final choice = Completer<bool>();
    _DevicePanel(app.current!, devices, session.account.userId, instead, choice);
    return choice.future;
  }

  /// What would play here goes there, and the page stays.
  void play(Action back, Future<bool> Function(QueuePlayer) play) {
    unawaited(play(session.player));
    // It only led here. A channel that began on a card has nothing to show either.
    if (app.current!.root.matches('.loading, .passed')) back();
    _origin = (page: app.current!, back: back);
  }

  /// The keys for playing are for what is on there, whatever page somebody is on. Only Play on something else that is on TV
  /// leads there from a channel: playWithKey in the client. Returns whether that is what was done.
  bool answer(ControlRequest request) {
    final device = devices.playing;
    final page = app.current!;
    if (app.session != session || device == null || session.isAnythingOn || page.hasOwnKeys) return false;
    if (request.isPlay && device.isChannel && _isOther(page.lit?.call(), device.item!)) return false;
    unawaited(device.answer(request is ControlSkip ? ControlSkip(session.step(request.by)) : request));
    return true;
  }

  bool _isOther(BaseItemDto? item, BaseItemDto channel) =>
      item != null &&
      item.id != channel.id &&
      session.profile.canPlayMedia &&
      (item.isTvChannel || item.isProgramme && (Programme.of(item)?.isOnAt(session.liveTv.now()) ?? false));

  /// Brings up the controls, or goes back to them.
  void control() {
    if (app.session != session || !session.isDirected) return;
    if (_controls case final shown?) return shown.comeForward();
    final page = app.current!;
    // These go by themselves, and would take it along.
    if (const ['watch', 'tuned', 'held', 'loading'].any((name) => page.root.classList.contains(name))) {
      web.window.requestAnimationFrame(((num _) => control()).toJS);
      return;
    }
    final origin = _origin;
    _controls = _RemoteControls(
      this,
      back: origin?.page == page ? origin!.back : app._beyond(page),
      onClose: () => _controls = null,
    );
  }

  void _tell(String text) => app.toasts.show(text, subject: 'device', icon: 'cast');

  static String _describe(RemoteDeviceNotice notice) => switch (notice.problem) {
    RemotePlayerProblem.gone => t('device_gone', {'name': notice.name}),
    RemotePlayerProblem.notAllowed => t('device_not_allowed', {'name': notice.name}),
    RemotePlayerProblem.failed => t('device_failed', {'name': notice.name}),
  };
}

extension on App {
  _OtherDevices othersFor(Session session) => _others ??= _OtherDevices(this, session);

  /// The way back for whoever goes on from something over [page]: to the page before it, but for Home.
  Action _beyond(Page page) => page.isA('home') ? places!.returnHome : page.back;
}

/// Everything that what plays here can go to, for as long as somebody looks at it.
class _DevicePanel extends _Drawer {
  _DevicePanel(Page source, this._devices, this._userId, this._instead, this._choice)
    : _used = _devices.current.value?.session.value.id ?? _thisDevice,
      super(source, around: 'item-menu') {
    // A film goes on below it.
    page.behind = source;
    unawaited(load(t('play_on'), _devices.getDevices, _show));
    _refresh = Timer.periodic(delay('panelRefresh'), (_) => unawaited(_look()));
    page.leave = _rest(page.leave);
  }

  static const _thisDevice = '';

  final RemoteDevices _devices;
  final String _userId;
  final Instead? _instead;
  final Completer<bool> _choice;
  final String _used;
  final _list = DeviceList();
  late final Timer _refresh;
  List<String> _ids = const [];

  Action _rest(Action leave) => () {
    _refresh.cancel();
    leave();
  };

  Future<void> _look() async {
    if (!page.isSeen || _ids.isEmpty) return;
    try {
      final found = await _devices.getDevices();
      if (page.active) _show(found);
    } on ApiException {
      // It stays as it is until the next time.
    }
  }

  void _show(List<SessionInfoDto> apps) {
    final others = _list.update(userId: _userId, apps: apps, casts: const []);
    final ids = [_thisDevice, for (final other in others) other.id];
    final focus = _ids.isEmpty ? max(0, ids.indexOf(_used)) : followHighlight(at, from: _ids, to: ids);
    _ids = ids;
    ask(
      t('play_on'),
      [
        _option(t('this_device'), () => _take(null), icon: 'display'),
        for (final other in others.cast<OtherApp>())
          _option(other.name, () => _take(other.session), detail: _describe(other.session), icon: 'cast'),
      ],
      chosen: {ids.indexOf(_used)},
      focus: focus,
    );
    if (others.isNotEmpty) return;
    root!.insertBefore(add(root!, 'nothing type-body', t('devices_none')), root!.querySelector('.clip'));
  }

  String _describe(SessionInfoDto session) =>
      [?session.client, if (session.userId != _userId) ?session.userName, ?session.nowPlayingItem?.name].join('  ·  ');

  void _take(SessionInfoDto? device) {
    if (device == null) _devices.release(isChosen: true);
    final choice = device == null || device.id == _used ? _begin() : _devices.choose(device, instead: _instead);
    unawaited(choice.then((made) => _choice.complete(made.isMade)));
  }

  /// What is to play instead, on the device that is in use by now.
  Future<DeviceChoice> _begin() async {
    await _instead?.begin();
    return const DeviceChoice.made();
  }

  @override
  void closed() {
    _refresh.cancel();
    super.closed();
  }

  @override
  void press(Key key) {
    super.press(key);
    if (!open && key != Key.ok && !_choice.isCompleted) _choice.complete(false);
  }
}
