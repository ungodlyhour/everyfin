part of 'pages.dart';

extension Watch on App {
  /// Starts exactly at the [position], and otherwise where somebody goes on.
  void watch(
    Session session,
    BaseItemDto target,
    Action back, {
    Duration? position,
    TrackChoice tracks = const TrackChoice(),
  }) {
    _play(
      session,
      back,
      (player) =>
          player.play(target, from: position ?? player.getResumePoint(target, target.resumePosition), tracks: tracks),
    );
  }

  void watchAll(Session session, Lineup lineup, Action back, {required bool shuffle}) {
    if (lineup.items.any((item) => item.isHeard)) music ??= MusicStrip(this, session);
    _play(
      session,
      back,
      (player) => player.playAll(lineup.items, start: lineup.start, from: lineup.from, isShuffled: shuffle),
    );
  }

  void _play(Session session, Action back, Future<bool> Function(QueuePlayer) play) =>
      session.isDirected ? othersFor(session).play(back, play) : _screen(session, back).start(play);

  _Watch _screen(Session session, Action back) =>
      session.usesSimpleHome ? _SimpleWatch.open(this, session, back) : _Watch(open('watch', back), session);
}

class _Watch implements _Stage {
  _Watch(this.page, this.session);

  @override
  final Page page;
  @override
  bool get isForChannels => false;
  final Session session;
  QueuePlayer get player => session.player;
  Playback get playback => session.playback;
  late final mark = Scrubber(player: player, profile: session.profile, steady: () => session.platform.clock.steady);
  late final controls = newBar();
  late final captions = _Captions(page.root, session.preferences);
  late final info = _Information(page.root, session);
  late final offers = _Offers(page, session, onAge: _settle);
  late final cover = _Cover(page, session);
  late final _fins = _waitingPicture(page);
  late final _badge = _GroupBadge(page, session, hasControls: () => controls.visible, hasRoom: () => _hasRoomForGroup);
  final _remove = <Action>[];
  Timer? _hide, _tick;
  bool _leaving = false;

  /// Whether the remote is on what is offered. Without the controls it always is, and with them for whoever went there.
  bool _isOnOffer = false;
  String? _item, _source;
  bool get _active => !_leaving && page.active && !session.hidden;
  bool get _next => player.state.value.phase == QueuePhase.upNext;
  bool get _busy => player.hasFailed || _next;
  bool get _winding => mark.target.value != null;

  bool get _hasRoomForGroup => !info.isShown;

  _WatchBar newBar() => _Controls(page, session, mark);

  void start(Future<bool> Function(QueuePlayer) play) {
    page.app._stage = this;
    page
      ..control = _media
      ..press = _press
      ..repeat = (key) {
        _press(key, repeat: true);
      }
      ..release = (key) {
        if (key == Key.left || key == Key.right) mark.release(key == Key.right ? 1 : -1);
      }
      ..onOther = _wake
      ..onHide = _hidePage
      ..onShow = _return
      ..leave = _dispose;
    final notices = playback.notices.listen(controls.notice);
    _remove.addAll([
      notices.cancel,
      _tellSilence(page.app, playback),
      player.state.listen((_) => _update()),
      playback.state.listen((_) => _update()),
      playback.subtitle.listen(captions.show),
      player.chapters.listen((_) => _refreshButtons()),
      player.queue.state.listen((_) => _refreshButtons()),
      for (final setting in [
        session.preferences.subtitleSize,
        session.preferences.subtitleHeight,
        session.preferences.subtitleColor,
        session.preferences.subtitleEdge,
        session.preferences.isSubtitleBold,
        session.preferences.subtitleBackground,
      ])
        setting.listen((_) {
          captions.style(session.preferences);
          captions.show(playback.subtitle.value);
        }),
      player.offer.listen((offer) {
        offers.hear(offer);
        _settle();
      }),
      if (const String.fromEnvironment('MEASURE') != '')
        playback.isSeeking.listen((seeking) => page.root.classList.toggle('seeking', seeking)),
      mark.target.listen((target) {
        if (const String.fromEnvironment('MEASURE') != '' && target != null) _mark('focus');
        page.root.classList.toggle('winding', target != null);
        if (target == null) _rest();
        _settle();
        controls.time();
      }),
      mark.sign.listen((_) => controls.time()),
      playback.position.listen((_) {
        if (!_winding) controls.time();
      }),
    ]);
    _remove.add(_TimeOver(page, session).dispose);
    _startClock();
    unawaited(play(player));
  }

  @override
  bool giveWay() => false;

  @override
  void checkWait() => _update();

  void _startClock() {
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      unawaited(player.tick());
      controls.tick();
    });
  }

  void _hidePage() {
    if (_leaving) return;
    _tick?.cancel();
    _hide?.cancel();
    info.hide();
    mark.cancel();
    controls.closeMenu();
    session.suspend();
  }

  Future<void> _return() async {
    await session.resume();
    if (!_active || _tick?.isActive == true) return;
    _startClock();
    _wake();
    await player.showAgain();
    _update();
  }

  /// Goes back to where it was started from, unless there is somewhere else to go.
  Future<void> _stop([Action? leave]) async {
    if (_leaving || !page.active) return;
    _leaving = true;
    _tick?.cancel();
    mark.cancel();
    await session.stop();
    if (page.active) (leave ?? page.back)();
  }

  void _dispose() {
    _tick?.cancel();
    _hide?.cancel();
    for (final remove in _remove) {
      remove();
    }
    mark.cancel();
    controls.dispose();
    offers.dispose();
    _badge.dispose();
    info.hide();
    if (page.app._stage == this) page.app._stage = null;
  }

  void _refreshButtons() {
    if (_active && player.canSelectTracks) controls.update(playback.state.value);
  }

  void _update() {
    if (!_active) return;
    if (player.isIdle) return session.isComingAlong ? null : unawaited(_stop());
    final queue = player.state.value;
    final state = playback.state.value;
    if (_item != queue.item?.id || _busy) {
      _item = queue.item?.id;
      mark.cancel();
      controls.hide();
    }
    if (!player.canSelectTracks || _source != state.source?.id) {
      _source = state.source?.id;
      controls.closeMenu();
    }
    if (player.hasFailed) {
      cover.fail(_reason, _ways);
    } else if (player.queue.state.value.next?.item case final next? when _next) {
      cover.announce(next, queue, onPlay: () => unawaited(player.next()), onBack: () => unawaited(_stop()));
    } else {
      cover.hide();
      if (player.canSelectTracks) {
        controls.update(state);
        if (state.phase == PlaybackPhase.paused) controls.show();
        _rest();
      } else if (queue.item case final item?) {
        controls.introduce(item);
      }
    }
    _fins.concealed =
        _busy || queue.phase != QueuePhase.loading && state.phase != PlaybackPhase.loading && !state.isStalled;
    _settle();
    info.update();
  }

  String get _unplayable => t('player_error_unplayable');

  String get _reason {
    final failure = player.state.value.failure;
    if (failure != null) return problem(failure);
    final state = playback.state.value;
    final device = session.platform.playing.player;
    final isFrozen =
        state.problem == PlaybackProblem.unplayable && device is AvPlayer && device.frozeAtStart(_item ?? '');
    return _explainPlayer(
      state.problem,
      otherwise: isFrozen ? t('cast_refused', {'name': player.state.value.item?.name ?? t('video')}) : _unplayable,
    );
  }

  List<_Step> get _ways {
    final isUnplayable =
        player.state.value.failure == null && playback.state.value.problem == PlaybackProblem.unplayable;
    return [
      (label: t('try_again'), icon: null, choose: () => unawaited(player.unpause())),
      if (isUnplayable && player.deliveries.isNotEmpty)
        (label: t('play_another_way'), icon: null, choose: controls.panel.deliveries),
      if (isUnplayable || _reason == t('error_unexpected'))
        (label: t('report_send'), icon: null, choose: () => unawaited(page.app._report(page))),
    ];
  }

  /// Whatever appears or goes, the remote always has something to hold on to.
  void _settle() {
    if (!_active) return;
    offers.show(isWanted: !_busy && player.canSelectTracks && !_winding && (controls.visible || !offers.isOld));
    _isOnOffer = offers.isShown && (_isOnOffer || !controls.visible);
    final isOnLine = player.canSelectTracks && controls.visible && !_isOnOffer && !controls.inMenu;
    page.root.classList.toggle('on-line', isOnLine);
    _badge.draw();
    if (controls.panel.open) return;
    if (_busy) return cover.enter();
    _isOnOffer && !controls.inMenu ? offers.enter() : offers.leave();
  }

  void _wake() {
    if (!_active || _busy) return;
    player.noteActivity();
    if (!player.canSelectTracks) return;
    _isOnOffer = false;
    controls.show();
    _rest();
    _settle();
  }

  void _rest() {
    _hide?.cancel();
    if (!controls.visible || controls.panel.open || _winding || playback.isPaused.value) return;
    _hide = Timer(delay('controlsTimeout'), () {
      // Somebody comes back to what they left.
      if (!page._isInFront) return page.whenInFront(_rest);
      controls.hide();
      _settle();
    });
  }

  void _press(Key key, {bool repeat = false}) {
    if (!_active) return;
    player.noteActivity();
    if (controls.panel.open) {
      controls.press(key, repeat: repeat);
      info.update();
      _settle();
      return _rest();
    }
    if (_busy) return key == Key.back ? unawaited(_stop()) : cover.press(key);
    switch (key) {
      case Key.back:
        return _goBack();
      case Key.ok when _winding:
        mark.confirm();
      case _ when _isOnOffer && offers.press(key):
        return _rest();
      case Key.up when offers.isShown && controls.visible && !controls.inMenu && !_isOnOffer:
        _isOnOffer = true;
        _settle();
        return _rest();
      case Key.up:
        controls.closeMenu();
      case Key.down when _isOnOffer && controls.visible:
        break;
      case Key.down when !controls.inMenu:
        final isOpen = player.canSelectTracks && playback.state.value.phase != PlaybackPhase.loading;
        if (isOpen && !_winding) controls.openMenu();
      case _ when controls.inMenu:
        controls.press(key, repeat: repeat);
        info.update();
      case Key.ok:
        unawaited(player.togglePause());
      case Key.left || Key.right:
        final direction = key == Key.right ? 1 : -1;
        repeat ? mark.repeat(direction) : mark.press(direction);
      case Key.down:
        break;
    }
    _wake();
  }

  /// Back first puts away what is over the video, and then leaves.
  void _goBack() {
    if (_winding) {
      mark.cancel();
      return _rest();
    }
    if (controls.visible && playback.state.value.phase == PlaybackPhase.playing) {
      controls.hide();
      return _settle();
    }
    if (_isOnOffer && !controls.visible) return player.dismissOffer();
    unawaited(_stop());
  }

  void _media(ControlRequest request) {
    if (!_active) return;
    player.noteActivity();
    switch (request) {
      case ControlPress(button: ControlButton.stop):
        return unawaited(_stop());
      case ControlPress(button: ControlButton.play):
        player.unpause();
      case ControlPress(button: ControlButton.pause):
        player.pause();
      case ControlPress(button: ControlButton.playPause):
        player.togglePause();
      case ControlPress(button: ControlButton.next):
        player.next();
      case ControlPress(button: ControlButton.previous):
        player.previous();
      case ControlSkip(:final by) when !_busy:
        mark.move(by.isNegative ? -1 : 1);
      default:
        break;
    }
    _wake();
  }
}
