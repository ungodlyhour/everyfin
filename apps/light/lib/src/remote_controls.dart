part of 'pages.dart';

typedef _OtherRow = ({String id, List<MenuChoice> actions});

/// Controls the player of the device chosen, over whatever somebody was doing here: ControlScreen in the client. It goes
/// when that is no longer the one chosen, or is not there any more.
class _RemoteControls {
  /// [back] shows the page below it anew, for whoever goes on from here.
  _RemoteControls(this.others, {required this.back, required this.onClose}) {
    _backdrop = Backdrop(page, session);
    _corner(page, session);
    final head = add(page.root, 'other-head');
    add(head, 'glyph cast');
    add(head, 'type-heading', device.name);
    add(head, 'type-small', device.session.value.client);
    final main = add(page.root, 'other-main');
    _cover = add(main, 'cover');
    final lines = add(main, 'other-lines');
    _idle = add(lines, 'other-idle type-title', t('device_idle'));
    _heading = _Heading(lines);
    _line = add(lines, 'other-time type-label');
    _clock = add(_line, 'other-at');
    final rail = add(_line, 'rail');
    _fill = add(rail, 'elapsed');
    _marker = add(rail, 'marker');
    _aim = add(add(_marker, 'bubble'), 'aim');
    _left = add(_line, 'other-left');
    _below = add(lines, 'other-rows');
    final leave = page.leave;
    page
      ..resume = _resumeOver(_source, (_) => others.control())
      ..press = _press
      ..repeat = ((key) => _press(key, isHeld: true))
      ..release = ((key) => _isOnLine ? _mark.release(key == Key.right ? 1 : -1) : null)
      ..control = _control
      ..hasOwnKeys = true
      ..onChannel = ((direction) => device.isChannel ? unawaited(_step(direction)) : null)
      ..leave = () {
        _dispose();
        leave();
      };
    _ticker = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => device.isPlaying && page.isSeen ? _time() : null,
    );
    _stops = [
      device.session.listen((_) => _draw()),
      device.queue.listen((_) => _draw()),
      _mark.target.listen((_) => _time()),
      _mark.sign.listen((_) => _time()),
      session.library.revision.listen((_) => unawaited(_learn())),
    ];
    _draw();
  }

  final _OtherDevices others;
  final Action back;
  final Action onClose;
  late final Page _source = others.app.current!;
  late final Page page = _overlay(_source, 'remote-controls covering', onClose: _dispose);
  Session get session => others.session;
  late final RemotePlayer device = others.devices.current.value!;
  late final Backdrop _backdrop;
  late final _mark = RemoteMark(remote: device, profile: session.profile, steady: () => session.platform.clock.steady);
  late final web.HTMLElement _cover, _idle, _line, _clock, _fill, _marker, _aim, _left, _below;
  late final _Heading _heading;
  late final List<Action> _stops;
  late final Timer _ticker;

  /// With what this person thinks of it, which the device does not tell.
  BaseItemDto? _details;
  String? _asked;

  /// On a channel, when the next programme begins.
  Timer? _change;

  List<_OtherRow> _rows = const [];
  Object? _shown, _shownBelow;
  Remote _places = Remote([1]);
  final _buttons = <List<web.HTMLElement>>[];

  bool get _isOnLine => _rows[_places.row].id == 'line';
  bool get isFavorite => device.item?.id == _details?.id && (_details?.isFavorite ?? false);

  void _dispose() {
    onClose();
    _ticker.cancel();
    _change?.cancel();
    for (final stop in _stops) {
      stop();
    }
    _mark.cancel();
    _backdrop.dispose();
    _asked = null;
  }

  /// Takes away what somebody has opened over it.
  void comeForward() {
    final app = others.app;
    for (var over = app.current!; over != page && page.root.contains(over.root); over = app.current!) {
      over.back();
    }
  }

  void close() {
    // Somebody is with the people, over all of it. It goes once they come back.
    for (final (page: below, holds: _) in others.app._below) {
      if (page.root.contains(below.root)) return below.whenInFront(close);
    }
    comeForward();
    page.back();
  }

  void _draw() {
    final item = device.item;
    if (item?.id != _asked) unawaited(_learn());
    final known = item == null || _details?.id != item.id ? item : _details;
    if (_shown != (item?.id, known)) {
      _shown = (item?.id, known);
      _drawItem(known);
    }
    final rows = <_OtherRow>[
      if (item != null) ...[
        if (_canWind) (id: 'line', actions: [(icon: '', label: '', choose: () => unawaited(device.togglePause()))]),
        (id: 'transport', actions: _transport),
      ],
      if (_choices case final choices when choices.isNotEmpty) (id: 'choices', actions: choices),
      (id: 'ways', actions: _ways),
    ];
    _places = _rearrange(rows);
    _rows = rows;
    _drawRows();
    _time();
  }

  bool get _canWind => device.duration > Duration.zero && (device.playState.canSeek ?? false);

  void _drawItem(BaseItemDto? item) {
    _idle.concealed = item != null;
    _cover
      ..concealed = item == null
      ..textContent = '';
    _heading.root.concealed = item == null;
    _backdrop.show(item?.backdrop);
    if (item == null) return;
    _cover.classList.toggle('square', item.isHeard || device.isChannel);
    _cover.classList.toggle('station', device.isChannel);
    // The logo of a channel does not cover that.
    if (item.poster == null || !device.isChannel) {
      final label = add(_cover, 'placeholder type-small missing-cover', item.name);
      add(label, item.isHeard ? 'glyph music' : 'glyph movie');
    }
    if (item.poster case final art?)
      picture(_cover, art, session, pixels(_cover.clientWidth), pixels(_cover.clientHeight));
    // On a channel, the programme is what matters.
    final subject = device.isChannel ? item.currentProgram ?? item : item;
    _heading
      ..update(subject, session)
      // There is room for this at every size of the display.
      ..overview.textContent = plainText(subject.overview ?? '')
      ..overview.style.setProperty('-webkit-line-clamp', '${size('otherSummary')}');
  }

  /// The highlight stays on what it was on. Once something plays, it starts over at the top.
  Remote _rearrange(List<_OtherRow> rows) {
    List<String> namesOf(_OtherRow row) => [for (final action in row.actions) action.label];
    final next = Remote([for (final row in rows) row.actions.length]);
    final hadItem = _rows.any((row) => row.id == 'transport');
    if (_rows.isEmpty || !hadItem && device.item != null) return next;
    for (final (index, row) in rows.indexed) {
      final before = _rows.indexWhere((old) => old.id == row.id);
      if (before < 0) continue;
      next.remember(index, followHighlight(_places.at(before), from: namesOf(_rows[before]), to: namesOf(row)));
    }
    return next..row = max(0, rows.indexWhere((row) => row.id == _rows[_places.row].id));
  }

  void _drawRows() {
    final level = device.can(GeneralCommandType.setVolume) ? _level : null;
    final looks = [
      for (final row in _rows) (row.id, [for (final action in row.actions) '${action.icon} ${action.label}'].join()),
    ];
    _line.concealed = device.item == null || device.duration == Duration.zero;
    final shown = '$looks $level';
    if (shown != _shownBelow) {
      _shownBelow = shown;
      _below.textContent = '';
      _buttons.clear();
      for (final row in _rows) {
        _buttons.add(row.id == 'line' ? [_line] : _drawRow(row, row.id == 'transport' ? level : null));
      }
    }
    page.select(_buttons[_places.row][_places.column]);
  }

  List<web.HTMLElement> _drawRow(_OtherRow row, String? beside) {
    final isWordless = row.id == 'transport';
    final line = add(_below, 'other-row actions');
    final buttons = <web.HTMLElement>[];
    for (final action in row.actions) {
      final button = add(line, isWordless ? 'button symbol' : 'button')..title = action.label;
      add(button, 'glyph ${action.icon}');
      if (!isWordless) button.appendChild(web.Text(action.label));
      buttons.add(button);
    }
    if (beside != null) add(line, 'other-level type-label', beside);
    return buttons;
  }

  String get _level => device.playState.isMuted ?? false
      ? t('volume_muted')
      : t('volume_level', {'level': device.playState.volumeLevel ?? PlaybackVolume.highest});

  /// Each jump takes the device a moment, so it goes there once the hand rests.
  void _time() {
    final target = _mark.target.value;
    final at = target ?? device.position;
    final whole = device.duration;
    final share = whole == Duration.zero ? 0 : (at.inMilliseconds / whole.inMilliseconds).clamp(0, 1);
    _write(_clock, formatClock(at));
    _write(_left, '-${formatClock(whole - at)}');
    _fill.style.transform = 'scaleX($share)';
    _marker.style.transform = 'translateX(${share * 100}%)';
    (_aim.parentElement! as web.HTMLElement).concealed = target == null;
    if (target != null) _write(_aim, _describeAim(_mark, target));
  }

  MenuChoice _order(String label, String icon, Future<void> Function() request) =>
      (icon: icon, label: label, choose: () => unawaited(request()));

  /// What does no harm comes first, because the remote can start there.
  List<MenuChoice> get _transport => [
    _order(device.isPlaying ? t('pause') : t('play'), device.isPlaying ? 'pause' : 'play', device.togglePause),
    if (device.playState.canSeek ?? false) ...[
      _order(t('skip_back'), 'rewind', () => _skip(-1)),
      _order(t('skip_forward'), 'forward', () => _skip(1)),
    ],
    _order(t('previous'), 'previous', device.previous),
    _order(t('next'), 'next', device.next),
    _order(t('stop'), 'stop', device.stop),
    if (device.can(GeneralCommandType.setVolume)) ...[
      _order(t('volume_down'), 'quieter', () => device.changeVolume(-volumeStep)),
      _order(t('volume_up'), 'volume', () => device.changeVolume(volumeStep)),
    ],
    if (device.can(GeneralCommandType.mute)) _order(t('mute'), 'muted', device.toggleMute),
  ];

  Future<void> _skip(int direction) =>
      device.seekBy(direction > 0 ? session.profile.skipForwardLength : -session.profile.skipBackLength);

  Future<void> _step(int direction) => direction > 0 ? device.next() : device.previous();

  List<MenuChoice> get _choices => [
    if (device.audioStreams.length > 1 && device.can(GeneralCommandType.setAudioStreamIndex))
      (icon: 'audio', label: t('audio'), choose: chooseAudio),
    if (device.subtitleStreams.isNotEmpty && device.can(GeneralCommandType.setSubtitleStreamIndex))
      (icon: 'subtitles', label: t('subtitles'), choose: chooseSubtitles),
    if (device.queue.value.items.length > 1) (icon: 'queue', label: t('queue'), choose: chooseFromQueue),
    if (device.item case final item?)
      (icon: isFavorite ? 'favorite' : 'favoriteBorder', label: t('favorite'), choose: () => _mind(item)),
    if (hasMenu) (icon: 'more', label: t('more'), choose: openMenu),
  ];

  void _mind(BaseItemDto item) =>
      unawaited(_attempt(page, () => session.library.setFavorite(item.id!, isFavorite: !isFavorite)));

  List<MenuChoice> get _ways => [
    if (others.devices.canTakeBack) (icon: 'display', label: t('watch_here'), choose: _takeBack),
    _order(t('disconnect'), 'disconnect', others.devices.letGo),
  ];

  /// Goes on here with what plays there.
  void _takeBack() {
    final devices = others.devices;
    final app = others.app;
    final item = device.item!;
    close();
    if (item.isHeard) {
      unawaited(devices.takeBack().then((_) => app.stripFor(session).open()));
      return;
    }

    if (item.type == BaseItemKind.tvChannel) {
      unawaited(device.stop());
      devices.release(isChosen: true);
      return session.usesSimpleHome
          ? app.tuneSimply(session, item, back)
          : _LivePage(app.open('live-tv', back), session, fromCard: true).tune(item);
    }

    app._screen(session, back).start((_) async {
      await devices.takeBack();
      return true;
    });
  }

  Future<void> _learn() async {
    _change?.cancel();
    final id = _asked = device.item?.id;
    if (id == null) return;
    try {
      final details = await session.library.getItem(id);
      if (id != _asked) return;
      _details = details;
      _draw();
      if (details.currentProgram?.endDate case final end?) {
        final left = end.difference(session.liveTv.now());
        // The server can be late with the next one.
        _change = Timer(left.isNegative ? _late : left + refreshDelay, () => unawaited(_learn()));
      }
    } on Exception {
      // The device says enough to go by.
    }
  }

  static const _late = Duration(minutes: 1);

  void _control(ControlRequest request) {
    if (device.item == null) return;
    final order = switch (request) {
      ControlPress(button: ControlButton.playPause) => device.togglePause,
      ControlPress(button: ControlButton.play) => device.unpause,
      ControlPress(button: ControlButton.pause) => device.pause,
      ControlPress(button: ControlButton.stop) => device.stop,
      ControlPress(button: ControlButton.next) => device.next,
      ControlPress(button: ControlButton.previous) => device.previous,
      ControlSkip(:final by) => () => _skip(by.isNegative ? -1 : 1),
      _ => null,
    };
    if (order != null) unawaited(order());
  }

  void _press(Key key, {bool isHeld = false}) {
    if (_mark.target.value != null && (key == Key.ok || key == Key.back)) {
      return key == Key.ok ? _mark.confirm() : _mark.cancel();
    }
    if (key == Key.back) return page.back();
    if (key == Key.ok) return _rows[_places.row].actions[_places.column].choose();
    if (_isOnLine && (key == Key.left || key == Key.right)) {
      final direction = key == Key.right ? 1 : -1;
      return isHeld ? _mark.repeat(direction) : _mark.press(direction);
    }
    if (_places.move(key)) return page.select(_buttons[_places.row][_places.column]);
    if (key == Key.up && !isHeld) page.upToMusic();
  }
}
