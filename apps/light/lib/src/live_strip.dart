part of 'pages.dart';

class _LiveStrip {
  _LiveStrip(this.live, this.channel) {
    root = add(live.page.root, 'live-strip');
    final info = add(root, 'live-info');
    icon = add(info, 'station-icon');
    station = add(info, 'eyebrow');
    delay = add(info, 'live-delay');
    title = add(root, 'live-title');
    progress = add(add(root, 'progress'), 'done');
    next = add(root, 'facts');
    message = add(root, 'live-message');
    actions = add(root, 'live-buttons');
    updates = [
      watch.channel.listen((item) {
        if (item != null && item.id != channel.id) _change(item);
      }),
      player.state.listen((_) => draw()),
      playback.state.listen((_) => draw()),
    ];
    tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      unawaited(player.tick());
      draw();
    });
  }

  final _LivePage live;
  BaseItemDto channel;
  LiveWatch get watch => live.session.watching;
  QueuePlayer get player => live.session.player;
  Playback get playback => player.playback;
  late final web.HTMLElement root, icon, station, delay, title, progress, next, message, actions;
  late final List<Action> updates;
  late final Timer tick;
  Timer? rest;
  bool hasPlayed = false;
  bool windingFailed = false;
  bool visible = true;
  LiveButton? button;
  final buttons = <LiveButton, web.HTMLElement>{};

  void tune(BaseItemDto item) {
    _change(item);
    unawaited(watch.goTo(item));
  }

  void _change(BaseItemDto item) {
    channel = item;
    hasPlayed = false;
    windingFailed = false;
    icon.textContent = '';
    if (item.channelLogo case final art?)
      picture(icon, art, live.session, pixels(size('channelLogo')), pixels(size('logoLine')));
    station.textContent = _channelName(item);
    final row = live.guide.knownIndexOf(item.id!);
    if (row != null) unawaited(live.guide.channels.value.visit(row));
    if (!live.guide.isBusy) unawaited(live.guide.loadNext([item.id!], live.now));
    show();
  }

  void step(int by) => unawaited(watch.step(by));

  void show({LiveButton? select}) {
    visible = true;
    button = select;
    rest?.cancel();
    rest = Timer(const Duration(seconds: 5), () {
      if (playback.state.value.phase == PlaybackPhase.playing && !player.hasFailed) hide();
    });
    draw();
  }

  void hide() {
    visible = false;
    button = null;
    root.style.display = 'none';
    if (live.listing == null && !live.dial.open) live.page.select(null);
  }

  void pause() {
    unawaited(player.pause());
    show(select: LiveButton.pause);
  }

  void toggle() {
    unawaited(player.togglePause());
    show(select: LiveButton.pause);
  }

  Future<void> wind(Duration by) async {
    if (!playback.isOpen || channel.id != playback.state.value.item?.id) return;
    final before = playback.position.value;
    final item = channel;
    windingFailed = !player.canSeek;
    show();
    if (windingFailed) return;
    await player.seekBy(by);
    if (item != channel || playback.isSeeking.value) return;
    if (by.isNegative && before > const Duration(seconds: 2) && playback.position.value >= before) {
      windingFailed = true;
    }
    draw();
  }

  void press(Key key) {
    switch (key) {
      case Key.back:
        if (button != null && !player.hasFailed) return hide();
        live.stop();
      case Key.up:
        step(-1);
      case Key.down:
        step(1);
      case Key.left || Key.right:
        final right = key == Key.right;
        if (button == null) {
          final profile = live.session.profile;
          wind(right ? profile.skipForwardLength : -profile.skipBackLength);
        } else {
          final index = buttons.keys.toList().indexOf(button!) + (right ? 1 : -1);
          show(select: buttons.keys.elementAt(index.clamp(0, buttons.length - 1)));
        }
      case Key.ok:
        switch (button) {
          case null:
            show(select: LiveButton.pause);
          case LiveButton.pause:
            toggle();
          case LiveButton.guide:
            live.browse(guideMode: true);
          case LiveButton.number:
            live.dial.pad();
          case LiveButton.last:
            if (watch.previous case final previous?) tune(previous);
          case LiveButton.live:
            windingFailed = false;
            unawaited(watch.catchUp());
            show();
          case LiveButton.retry:
            unawaited(player.retry());
            show();
        }
    }
  }

  String _failure() {
    final error = player.state.value.failure;
    if (error is ApiException) return problem(error);
    return switch (playback.state.value.problem) {
      PlaybackProblem.notAllowed => t('player_error_not_allowed'),
      PlaybackProblem.serverUnreachable => t('error_server_unreachable'),
      PlaybackProblem.noPlayer => t('player_error_missing', {'app': appName}),
      _ => hasPlayed ? t('live_stopped') : t('player_error_channel'),
    };
  }

  void draw() {
    if (live.strip != this || live.listing != null || live.dial.open) return;
    final state = playback.state.value;
    final current = player.state.value.item?.id == channel.id;
    final failed = current && player.hasFailed;
    final playing = current && state.item?.id == channel.id && state.phase == PlaybackPhase.playing;
    if (playing && !hasPlayed) {
      hasPlayed = true;
      if (rest?.isActive != true) return show();
    }
    if (failed && button == null) button = LiveButton.retry;
    if (failed || !playing) visible = true;
    if (!visible) return;
    root.style.display = '';
    final paused = current && state.phase == PlaybackPhase.paused;
    final at = watch.shownAt;
    final showing = live.guide.lookAt(channel.id!, at);
    final programme = showing.now.programme;
    if (!showing.now.isLoaded && !live.guide.isBusy) unawaited(live.guide.loadNext([channel.id!], at));
    title.textContent = programme?.name ?? (showing.now.isLoaded ? t('no_guide') : '…');
    progress.style.width = '${100 * (programme?.progressAt(at) ?? 0)}%';
    final behind = current && (watch.isBehind || paused);
    delay.textContent = behind
        ? '-${formatClock(watch.behind)}'
        : programme == null
        ? ''
        : liveHours(programme);
    final after = showing.next;
    next.textContent = after == null ? '' : t('next_at', {'time': liveTime(after.start), 'name': after.name});
    message.textContent = failed
        ? _failure()
        : windingFailed
        ? t('live_cannot_wind')
        : paused
        ? t('pause')
        : !playing || state.isStalled
        ? '…'
        : '';
    if (button == null) {
      actions.style.display = 'none';
      live.page.select(null);
      return;
    }
    actions.style.display = '';
    final choices = liveButtons(failed: failed, previous: watch.previous != null, behind: behind);
    if (!choices.contains(button)) button = choices.first;
    if (buttons.length != choices.length || !choices.every(buttons.containsKey)) {
      buttons.clear();
      actions.textContent = '';
      for (final command in choices) {
        buttons[command] = add(actions, 'button', switch (command) {
          LiveButton.pause => '',
          LiveButton.guide => t('guide'),
          LiveButton.number => t('channel_number'),
          LiveButton.last => t('last_channel'),
          LiveButton.live => t('go_to_live'),
          LiveButton.retry => t('try_again'),
        });
      }
    }
    buttons[LiveButton.pause]?.textContent = paused ? t('play') : t('pause');
    live.page.select(buttons[button]);
  }

  void remove() {
    for (final cancel in updates) {
      cancel();
    }
    rest?.cancel();
    tick.cancel();
    root.remove();
  }
}
