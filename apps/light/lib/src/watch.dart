part of 'pages.dart';

extension Watch on App {
  void watch(Session session, BaseItemDto target, Action back, {Duration? position}) {
    _screen(
      session,
      back,
    ).start((player) => player.play(target, from: player.getResumePoint(target, position ?? target.resumePosition)));
  }

  void watchAll(Session session, Lineup lineup, Action back, {required bool shuffle}) {
    if (lineup.items.any((item) => item.isHeard)) music ??= MusicStrip(this, session);
    _screen(
      session,
      back,
    ).start((player) => player.playAll(lineup.items, start: lineup.start, from: lineup.from, isShuffled: shuffle));
  }

  _Watch _screen(Session session, Action back) =>
      session.usesSimpleHome ? _SimpleWatch.open(this, session, back) : _Watch(open('watch', back), session);
}

class _Watch {
  _Watch(this.page, this.session);

  final Page page;
  final Session session;
  QueuePlayer get player => session.player;
  Playback get playback => session.playback;
  late final mark = Scrubber(player: player, profile: session.profile, steady: () => session.platform.clock.steady);
  late final controls = newBar();
  late final captions = _Captions(page.root, session.preferences);
  late final info = _Information(page.root, session);
  late final prompt = add(page.root, 'button offer');
  late final message = add(page.root, 'watch-message');
  late final reason = add(message, 'name');
  late final action = add(message, 'button');
  final _remove = <Action>[];
  Timer? _hide, _dismiss, _tick;
  bool _leaving = false, _offered = false;
  bool _showOnOpen = false;
  String? _item, _source;
  bool get _active => !_leaving && page.active && !session.hidden;
  bool get _next => player.state.value.phase == QueuePhase.upNext;
  bool get _busy => player.hasFailed || _next;
  bool get _winding => mark.target.value != null;

  _WatchBar newBar() => _Controls(page, session, mark);

  void start(Future<bool> Function(QueuePlayer) play) {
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
      player.offer.listen(_offer),
      if (const String.fromEnvironment('MEASURE') != '')
        playback.isSeeking.listen((seeking) => page.root.classList.toggle('seeking', seeking)),
      mark.target.listen((target) {
        if (const String.fromEnvironment('MEASURE') != '' && target != null) _mark('focus');
        page.root.classList.toggle('winding', target != null);
        if (target == null) _rest();
        _showOffer();
        controls.time();
      }),
      mark.sign.listen((_) => controls.time()),
      playback.position.listen((_) {
        if (!_winding) controls.time();
      }),
    ]);
    _startClock();
    unawaited(play(player));
  }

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
    _dismiss?.cancel();
    for (final remove in _remove) {
      remove();
    }
    mark.cancel();
    controls.dispose();
    info.hide();
  }

  void _refreshButtons() {
    if (_active && player.canSelectTracks) controls.update(playback.state.value);
  }

  void _update() {
    if (!_active) return;
    if (player.isIdle) return unawaited(_stop());
    final queue = player.state.value;
    final state = playback.state.value;
    if (_item != queue.item?.id || _busy) {
      _showOnOpen = false;
      _item = queue.item?.id;
      mark.cancel();
      controls.hide();
    }
    if (!player.canSelectTracks || _source != state.source?.id) {
      _source = state.source?.id;
      controls.closeMenu();
    }
    if (player.hasFailed) {
      final device = session.platform.playing.player;
      reason.textContent = switch (queue.failure) {
        PlaybackNotAllowed() => t('player_error_not_allowed'),
        TimeIsOver() => t('time_over_note'),
        final Exception error => problem(error),
        _ => switch (state.problem) {
          PlaybackProblem.notAllowed => t('player_error_not_allowed'),
          PlaybackProblem.serverUnreachable => t('error_server_unreachable'),
          PlaybackProblem.noPlayer => t('player_error_missing', {'app': appName}),
          PlaybackProblem.unplayable when device is AvPlayer && device.frozeAtStart(_item ?? '') => t('cast_refused', {
            'name': queue.item?.name ?? t('video'),
          }),
          _ => _unplayable,
        },
      };
      action.textContent = t('try_again');
    } else if (_next) {
      reason.textContent = _following(player.queue.state.value.next?.item, queue.secondsLeft, queue.isAskingToGoOn);
      action.textContent = t('play_now');
    } else {
      reason.textContent = queue.phase == QueuePhase.loading || state.phase == PlaybackPhase.loading
          ? '…'
          : state.isStalled
          ? t('coming_stalled')
          : '';
      action.textContent = '';
      if (player.canSelectTracks) {
        controls.update(state);
        if (_showOnOpen || state.phase == PlaybackPhase.paused) controls.show();
        _showOnOpen = false;
        _rest();
      }
    }
    action.classList.toggle('selected', _busy);
    _showOffer();
    info.update();
  }

  String get _unplayable => t('player_error_unplayable');

  String _following(BaseItemDto? item, int? seconds, [bool asking = false]) => [
    if (asking)
      t('still_watching')
    else if (seconds == null)
      t('next_episode')
    else
      t('up_next', {'time': formatClock(Duration(seconds: seconds))}),
    ?item?.episodeCode,
    ?item?.name,
  ].join('   ·   ');

  void _offer(Offer? offer) {
    _dismiss?.cancel();
    _offered = offer != null;
    prompt.textContent = switch (offer) {
      SkipOffer(:final segment) => switch (segment.type) {
        MediaSegmentType.intro => t('skip_intro'),
        MediaSegmentType.recap => t('skip_recap'),
        MediaSegmentType.outro => t('skip_credits'),
        MediaSegmentType.preview => t('skip_preview'),
        MediaSegmentType.commercial => t('skip_commercial'),
        _ => t('skip'),
      },
      NextOffer(:final item, :final secondsLeft) => _following(item, secondsLeft),
      SleepOffer(:final secondsLeft) => t('sleep_ends', {'time': formatClock(Duration(seconds: secondsLeft))}),
      null => '',
    };
    if (offer is SkipOffer) {
      _dismiss = Timer(delay('offerTimeout'), () {
        _offered = false;
        _showOffer();
      });
    }
    _showOffer();
  }

  void _showOffer() {
    prompt.concealed =
        _busy || player.offer.value == null || controls.inMenu || _winding || !(_offered || controls.visible);
    prompt.classList.toggle('selected', !prompt.concealed);
    page.root.classList.toggle('has-offer', !prompt.concealed);
  }

  void _wake() {
    if (!_active || _busy) return;
    player.noteActivity();
    if (!player.canSelectTracks) {
      _showOnOpen = true;
      return;
    }
    controls.show();
    _rest();
    _showOffer();
  }

  void _rest() {
    _hide?.cancel();
    if (!controls.visible || controls.inMenu || _winding || playback.isPaused.value) return;
    _hide = Timer(delay('controlsTimeout'), () {
      controls.hide();
      _showOffer();
    });
  }

  void _press(Key key, {bool repeat = false}) {
    if (!_active) return;
    player.noteActivity();
    if (_busy) {
      if (key == Key.ok) player.unpause();
      if (key == Key.back) _stop();
      return;
    }
    if (controls.inMenu) {
      controls.press(key, repeat: repeat);
      info.update();
    } else if (_winding && (key == Key.ok || key == Key.back)) {
      key == Key.ok ? mark.confirm() : mark.cancel();
    } else if (!prompt.concealed && (key == Key.ok || key == Key.back)) {
      key == Key.ok ? player.acceptOffer() : player.dismissOffer();
    } else if (key == Key.back) {
      return unawaited(_stop());
    } else if (key == Key.ok) {
      player.togglePause();
    } else if (key == Key.left || key == Key.right) {
      final direction = key == Key.right ? 1 : -1;
      repeat ? mark.repeat(direction) : mark.press(direction);
    } else if (key == Key.down &&
        !_winding &&
        player.canSelectTracks &&
        playback.state.value.phase != PlaybackPhase.loading) {
      controls.openMenu();
    }
    _wake();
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
