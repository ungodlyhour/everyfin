part of 'pages.dart';

extension SimpleWatching on App {
  /// Shows the channel a programme is on. One that is being recorded can also be seen from its beginning: watchProgramme
  /// in the client.
  void onAirSimply(Session session, Programme show, Action back, {bool liveOnly = false}) {
    void live() =>
        load(() => session.liveTv.getChannel(show.channelId), (channel) => tuneSimply(session, channel, back), back);
    if (liveOnly || !show.isRecordingAt(session.liveTv.now())) return live();
    _ask(
      current!,
      show.name,
      detail: t('recording_running'),
      answers: [(t('watch_live'), live), (t('watch_from_start'), () => fromBeginning(session, show, back, live))],
    );
  }

  /// With another device chosen there is nothing to see of it here.
  void tuneSimply(Session session, BaseItemDto channel, Action back) => session.isDirected
      ? othersFor(session).play(back, (player) => player.play(channel))
      : _SimpleWatch.open(this, session, back).tune(channel);
}

/// A film or a channel with a few large buttons, as the player of the client has them with the simple home page. Back leads
/// to the six places, wherever it was started.
class _SimpleWatch extends _Watch {
  _SimpleWatch(super.page, super.session);

  factory _SimpleWatch.open(App app, Session session, Action back) =>
      _SimpleWatch(app.open('watch simple-watch', back), session);

  /// Only while a channel is on.
  LiveWatch? live;
  @override
  bool get isForChannels => live != null;

  /// Out of sight since the channel last played.
  bool _isAway = false;
  late final _dial = _LiveDial(page, session, isWatching: () => true, tune: tune, closed: _rest);

  /// A change belongs to this video alone.
  SimpleSubtitles choice = SimpleSubtitles.off;

  @override
  _SimpleBar newBar() => _SimpleBar(this);
  _SimpleBar get _bar => controls as _SimpleBar;

  @override
  String get _unplayable => live == null ? super._unplayable : t('player_error_channel');

  void tune(BaseItemDto channel) {
    if (live case final watching?) return unawaited(watching.goTo(channel));
    follow();
    start((_) => live!.goTo(channel));
  }

  /// From now on a channel is on, which may be so already.
  void follow() {
    final watching = live = session.watching;
    _remove.add(
      watching.channel.listen((_) {
        mark.cancel();
        controls.hide();
        _settle();
      }),
    );
    page
      ..onChannel = _step
      ..onDigit = (digit) {
        if (_active && !controls.panel.open) _dial.type(digit);
      };
  }

  void _step(int by) {
    if (!_active || _dial.open || controls.panel.open) return;
    player.noteActivity();
    unawaited(live!.step(by));
  }

  void goHome() => unawaited(_stop(page.app.startAgain));

  /// A channel gives its tuner back. Whoever returns finds the six places, or the channel again if a group has it.
  @override
  void _hidePage() {
    _isAway = live != null && session.group.value != null;
    if (live == null || _leaving || _isAway) return super._hidePage();
    _leaving = true;
    unawaited(session.playback.suspend());
    unawaited(session.stop());
    page.app.startAgain();
  }

  /// There are only the large words and buttons, and the name of what plays stands where the group would be.
  @override
  bool get _hasRoomForGroup => false;

  @override
  void checkWait() => _isAway && session.group.value == null ? goHome() : super.checkWait();

  @override
  void _dispose() {
    _dial.close();
    super._dispose();
  }

  @override
  void _update() {
    if (playback.state.value.phase == PlaybackPhase.playing) _isAway = false;
    if (_item != player.state.value.item?.id) useSubtitles(session.board.page?.subtitles ?? SimpleSubtitles.off);
    super._update();
  }

  void useSubtitles(SimpleSubtitles next) {
    choice = next;
    captions
      ..share = next == SimpleSubtitles.large ? size('largeSubtitles') / 100 : 1
      ..style(session.preferences);
  }

  @override
  void _wake() {
    if (!_active || _busy) return;
    player.noteActivity();
    _rest();
  }

  @override
  void _settle() {
    super._settle();
    if (_active && !_bar.panel.open && !_busy) _bar.light(isOnOffer: _isOnOffer);
  }

  void pause() {
    if (live == null) unawaited(player.pause());
    if (player.canSelectTracks && !_busy) _toButtons();
  }

  void resume() {
    unawaited(player.unpause());
    controls.hide();
    _settle();
  }

  void _toButtons() {
    controls.show();
    _isOnOffer = false;
    _settle();
    _rest();
  }

  @override
  void _press(Key key, {bool repeat = false}) {
    if (!_active) return;
    player.noteActivity();
    if (_dial.open) return _dial.press(key);
    if (controls.panel.open) return controls.press(key, repeat: repeat);
    if (key == Key.back) return goHome();
    if (live != null && (key == Key.up || key == Key.down)) return _step(key == Key.up ? 1 : -1);
    if (_busy) return cover.press(key);
    if (_isOnOffer && offers.press(key)) return _rest();
    if (_isOnOffer && key == Key.down) return _toButtons();
    if (_bar.hasButtons) {
      if (key == Key.up && offers.isShown) {
        _isOnOffer = true;
        _settle();
      } else if (!_isOnOffer) {
        _bar.buttons.press(key);
      }
      return _rest();
    }
    if (!player.canSelectTracks) return;
    if (key == Key.left || key == Key.right) {
      final direction = key == Key.right ? 1 : -1;
      repeat ? mark.repeat(direction) : mark.press(direction);
    } else if (key == Key.ok) {
      _winding ? mark.confirm() : pause();
    }
  }

  @override
  void _media(ControlRequest request) {
    if (!_active) return;
    player.noteActivity();
    switch (request) {
      case ControlPress(button: ControlButton.stop):
        goHome();
      case ControlPress(button: ControlButton.play):
        resume();
      case ControlPress(button: ControlButton.playPause) when playback.isPaused.value && !_busy:
        resume();
      case ControlPress(button: ControlButton.playPause || ControlButton.pause) when !_busy:
        pause();
      case ControlPress(button: ControlButton.next):
        unawaited(player.next());
      case ControlPress(button: ControlButton.previous):
        unawaited(player.previous());
      case ControlSkip(:final by) when !_busy && player.canSelectTracks:
        mark.move(by.isNegative ? -1 : 1);
      default:
        break;
    }
  }
}

/// What plays, how much of it is left, and what there is to do: SimpleControls in the client.
class _SimpleBar implements _WatchBar {
  _SimpleBar(this.watch) : root = add(watch.page.root, 'simple-bar')..concealed = true {
    final head = add(root, 'simple-head');
    _name = add(head, 'simple-name type-playing');
    _hour = add(head, 'type-playingHour');
    _line = add(root, 'simple-line');
    _elapsed = add(add(_line, 'simple-rail'), 'elapsed');
    _left = add(_line, 'simple-left type-playingLeft');
    buttons = _LargeButtons(watch.page, root);
  }

  final _SimpleWatch watch;
  final web.HTMLElement root;
  late final web.HTMLElement _name, _hour, _line, _elapsed, _left;
  late final _LargeButtons buttons;
  @override
  late final panel = _PlayingOptions(watch.page, watch.session, watch.page.root, _closed);
  bool _isWanted = false;

  @override
  bool get visible => _isWanted;
  bool get hasButtons => _isWanted && !watch._winding;
  @override
  bool get inMenu => false;

  /// Nothing stands over a film here before somebody asks for it.
  @override
  void introduce(BaseItemDto item) {}

  @override
  void show() {
    if (_isWanted) return;
    _isWanted = true;
    watch.page.root.classList.add('has-bar');
    time();
    final isLive = watch.live != null;
    buttons
      ..at = null
      ..draw([
        if (!isLive) _large(t('simple_carry'), watch.resume, icon: 'play'),
        _large(t('subtitles'), openMenu),
        if (!isLive)
          _large(t('simple_again'), () {
            unawaited(watch.player.seekTo(Duration.zero));
            watch.resume();
          }),
        _large(t('home'), watch.goHome, icon: 'home'),
      ]);
  }

  @override
  void hide() {
    closeMenu();
    if (!_isWanted) return;
    _isWanted = false;
    watch.page.root.classList.remove('has-bar');
    light(isOnOffer: false);
    time();
  }

  void light({required bool isOnOffer}) {
    if (hasButtons && !isOnOffer) return buttons.enter();
    buttons.leave();
    if (watch.page.focus?.closest('.large-row') != null) watch.page.select(null);
  }

  @override
  void update(PlaybackState state) {
    _write(_name, (watch.live?.channel.value ?? state.item)?.name ?? '');
    time();
  }

  @override
  void time() {
    final target = watch.mark.target.value;
    root.concealed = !_isWanted && target == null;
    if (root.concealed) return;
    buttons.root.concealed = target != null;
    _write(_hour, formatTime(watch.session.platform.clock.now()));
    _line.concealed = watch.live != null;
    final whole = watch.playback.state.value.duration;
    final at = target ?? watch.playback.position.value;
    final share = whole > Duration.zero ? (at.inMilliseconds / whole.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    _elapsed.style.transform = 'scaleX($share)';
    _write(_left, whole > Duration.zero ? timeLeft(whole - at) : formatClock(at));
  }

  @override
  void tick() => time();

  @override
  void notice(PlaybackNotice event) {
    if (_describeNotice(event) case final text?) _notice(watch.page, text);
  }

  /// Which subtitles there are to be. They are always in the language of the person.
  @override
  void openMenu() {
    final session = watch.session;
    final source = watch.playback.state.value.source;
    if (source == null || session.simpleTrack(source, SimpleSubtitles.on) == noSubtitles) {
      return _notice(watch.page, t('simple_no_subtitles'));
    }
    watch.page.root.classList.add('has-list');
    panel.show(t('subtitles'), [
      for (final choice in SimpleSubtitles.values)
        (
          name: switch (choice) {
            SimpleSubtitles.off => t('off'),
            SimpleSubtitles.on => t('on'),
            SimpleSubtitles.large => t('simple_large'),
          },
          on: choice == watch.choice,
          choose: () {
            if (source != watch.playback.state.value.source) return;
            watch.useSubtitles(choice);
            final track = session.simpleTrack(source, choice);
            unawaited(watch.playback.selectSubtitle(track == noSubtitles ? null : track));
          },
        ),
    ]);
  }

  void _closed() {
    watch.page.root.classList.remove('has-list');
    watch._settle();
    watch._rest();
  }

  @override
  void press(Key key, {required bool repeat}) => panel.press(key);

  @override
  void closeMenu() {
    if (!panel.open) return;
    panel.clear();
    watch.page.root.classList.remove('has-list');
  }

  @override
  void dispose() => closeMenu();
}
