part of 'pages.dart';

/// What can be chosen on another device besides its buttons: control_menu in the client.
extension on _RemoteControls {
  void chooseAudio() {
    final chosen = device.playState.audioStreamIndex;
    _chooseTrack(t('audio'), _list(device.audioStreams, chosen), chosen, device.selectAudio);
  }

  void chooseSubtitles() {
    final chosen = device.playState.subtitleStreamIndex ?? noSubtitles;
    _chooseTrack(
      t('subtitles'),
      [(index: noSubtitles, label: t('off'), detail: null), ..._list(device.subtitleStreams, chosen)],
      chosen,
      (index) => device.selectSubtitle(index == noSubtitles ? null : index),
    );
  }

  List<TrackLine> _list(List<MediaStream> tracks, int? chosen) =>
      listTracks(tracks, languages: trackLanguages(session.profile, session.preferences, tracks, selected: chosen));

  void _chooseTrack(String title, List<TrackLine> lines, int? chosen, Future<void> Function(int index) select) {
    final at = lines.indexWhere((line) => line.index == chosen);
    _Drawer(page).ask(
      title,
      [for (final (:index, :label, :detail) in lines) _option(label, () => unawaited(select(index)), detail: detail)],
      chosen: {at},
      focus: max(0, at),
    );
  }

  void chooseFromQueue() {
    final RemoteQueue(:items, :index) = device.queue.value;
    _Drawer(page).ask(
      t('queue'),
      [
        for (final (at, item) in items.indexed)
          _option(
            captionAnywhere(item).title,
            () => at == index ? null : unawaited(device.jumpTo(at)),
            detail: captionAnywhere(item).detail,
          ),
      ],
      chosen: {index},
      focus: index,
    );
  }

  /// Whether there is anything else that the device says it can do.
  bool get hasMenu => _others(page).isNotEmpty;

  void openMenu() => _RemoteMenu(this);

  List<_Option> _others(Page over) {
    final repeat = device.playState.repeatMode ?? RepeatMode.repeatNone;
    final isShuffled = device.playState.playbackOrder == PlaybackOrder.shuffle;
    final hasItem = device.item != null;
    _Option? place(GeneralCommandType command, core.Place place, String label, String icon) =>
        device.can(command) ? _option(label, () => unawaited(device.open(place)), icon: icon) : null;

    return [
      if (hasItem && device.can(GeneralCommandType.setRepeatMode))
        _option(
          t('repeat'),
          () => unawaited(device.setRepeat(repeat.after)),
          chosen: switch (repeat) {
            RepeatMode.repeatOne => t('repeat_this'),
            RepeatMode.repeatAll => t('repeat_queue'),
            _ => t('off'),
          },
          icon: repeat == RepeatMode.repeatOne ? 'repeatOne' : 'repeat',
        ),
      if (hasItem && device.can(GeneralCommandType.setShuffleQueue))
        _option(
          t('shuffle'),
          () => unawaited(device.setOrder(isShuffled ? PlaybackOrder.defaultValue : PlaybackOrder.shuffle)),
          isOn: isShuffled,
          icon: 'shuffle',
        ),
      if (device.can(GeneralCommandType.moveUp) && device.can(GeneralCommandType.select))
        _option(t('remote_pad'), () => _RemotePad(over, device), icon: 'remote'),
      if (device.can(GeneralCommandType.sendString))
        _option(
          t('remote_type'),
          () => _enter(over, t('remote_type'), t('remote_type_help', {'name': device.name}), device.type),
          icon: 'keyboard',
        ),
      if (device.can(GeneralCommandType.displayMessage))
        _option(t('remote_message'), () => _tell(over), icon: 'message'),
      ?place(GeneralCommandType.goHome, core.Place.home, t('remote_home'), 'home'),
      ?place(GeneralCommandType.goToSearch, core.Place.search, t('remote_search'), 'search'),
      ?place(GeneralCommandType.goToSettings, core.Place.settings, t('remote_settings'), 'settings'),
    ];
  }

  void _tell(Page over) => _enter(
    over,
    t('remote_message'),
    t('remote_message_help', {'name': device.name}),
    (text) async =>
        text.isEmpty ? null : await device.tell(text, title: t('message_from', {'name': session.account.userName})),
  );

  void _enter(Page over, String title, String detail, Future<void> Function(String text) done) {
    final form = Menu(_overlay(over, 'credentials typing covering'), title);
    add(form.panel, 'typing-help type-body', detail);
    final field = form.input('');
    form.button(t('done'), () {
      form.page.back();
      unawaited(done(field.value));
    });
  }
}

/// Stays while somebody changes things there, and shows what has come of it.
class _RemoteMenu extends _Ticks {
  _RemoteMenu(this._controls) : super(_controls.page) {
    _stop = _controls.device.session.listen((_) => page.app.current == page ? _draw() : null);
    page.whenBrowsing = _draw;
    _draw();
  }

  final _RemoteControls _controls;
  late final Action _stop;

  void _draw() => ask(t('more'), _controls._others(page), focus: open ? at : 0);

  @override
  void closed() {
    _stop();
    super.closed();
  }
}

/// Lends the arrows and OK of the remote in the hand to another device, until Back: remote_pad in the client.
class _RemotePad {
  _RemotePad(Page source, this._device) : _page = _overlay(source, 'over') {
    final panel = add(_page.root, 'drawer library-options');
    add(panel, 'name', t('remote_pad'));
    add(panel, 'pad-help type-body', t('remote_pad_help', {'name': _device.name}));
    final keys = add(panel, 'pad');
    _keys = {
      for (final (button, icon) in _signs)
        button: add(add(keys, 'pad-key ${button.name}'), 'glyph $icon').parentElement!,
    };
    _page
      ..select(null)
      ..press = _press
      ..repeat = ((key) => _isSending ? null : _press(key))
      ..release = _release;
  }

  static const _signs = [
    (RemoteButton.up, 'arrowUp'),
    (RemoteButton.left, 'arrowLeft'),
    (RemoteButton.select, 'check'),
    (RemoteButton.right, 'arrowRight'),
    (RemoteButton.down, 'arrowDown'),
  ];

  final RemotePlayer _device;
  final Page _page;
  late final Map<RemoteButton, web.Element> _keys;
  Timer? _hold, _flash;
  bool _isSending = false;

  void _press(Key key) {
    switch (key) {
      case Key.back:
        _hold?.cancel();
        _page.back();
      case Key.ok:
        _hold = Timer(delay('holdDelay'), () => unawaited(_send(RemoteButton.back)));
      case Key.up:
        unawaited(_send(RemoteButton.up));
      case Key.down:
        unawaited(_send(RemoteButton.down));
      case Key.left:
        unawaited(_send(RemoteButton.left));
      case Key.right:
        unawaited(_send(RemoteButton.right));
    }
  }

  void _release(Key key) {
    if (key != Key.ok || _hold?.isActive != true) return;
    _hold!.cancel();
    unawaited(_send(RemoteButton.select));
  }

  Future<void> _send(RemoteButton button) async {
    _flash?.cancel();
    void light(RemoteButton? pressed) {
      for (final MapEntry(:key, :value) in _keys.entries) {
        value.classList.toggle('pressed', key == pressed);
      }
    }

    light(button);
    _flash = Timer(delay('padFlash'), () => light(null));
    _isSending = true;
    await _device.press(button);
    _isSending = false;
  }
}
