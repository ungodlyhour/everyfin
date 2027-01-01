part of 'pages.dart';

class _LiveStrip {
  _LiveStrip(this.live, this.channel) {
    root = add(live.page.root, 'live-strip');
    final info = add(root, 'live-info');
    station = add(info, 'eyebrow type-heading');
    icon = add(info, 'station-icon');
    clock = add(root, 'live-clock type-label');
    title = add(root, 'live-title type-title');
    next = add(root, 'facts type-small');
    timeline = add(root, 'readout type-label');
    stateIcon = add(timeline, 'state');
    start = add(timeline, 'place');
    final rail = add(timeline, 'rail');
    progress = add(rail, 'elapsed');
    marker = add(rail, 'marker');
    end = add(timeline, 'length');
    message = add(root, 'live-message');
    actions = add(root, 'live-buttons');
    updates = [
      watch.channel.listen((item) {
        // The time to sleep has come, or somebody has ended it from elsewhere.
        if (item == null) return live.stop();
        if (item.id != channel.id) _change(item);
      }),
      player.offer.listen((_) => _showOffer()),
      player.state.listen((_) => draw()),
      playback.state.listen((_) => draw()),
      _TimeOver(live.page, live.session).dispose,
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
  late final web.HTMLElement root, icon, station, clock, title, progress, next, message, actions;
  late final _fins = _waitingPicture(live.page);
  late final _prompt = add(live.page.root, 'button offer')..concealed = true;
  late final web.HTMLElement timeline, stateIcon, start, end, marker;
  Record? layout;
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
    favorite = item.isFavorite;
    live.options.clear();
    hasPlayed = false;
    windingFailed = false;
    icon.textContent = '';
    if (item.channelLogo case final art?)
      picture(icon, art, live.session, pixels(widthOf('stripLogo')), pixels(heightOf('stripLogo')));
    station.textContent = describeChannel(item);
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
    rest = Timer(delay('controlsTimeout'), () {
      if (live.listing != null || live.options.open || live.dial.open || !live.page.active) return;
      if (playback.state.value.phase == PlaybackPhase.playing && !player.hasFailed) hide();
    });
    draw();
  }

  void hide() {
    visible = false;
    button = null;
    _fins.concealed = true;
    root.style.display = 'none';
    _showOffer();
    if (live.listing == null && !live.dial.open) live.page.select(null);
  }

  /// Whether to stay awake. It has OK and Back as long as nobody is on the buttons or in a list.
  void _showOffer() {
    final offer = player.offer.value;
    if (offer is SleepOffer) {
      _write(_prompt, t('sleep_ends', {'time': formatClock(Duration(seconds: offer.secondsLeft))}));
    }
    _prompt.concealed =
        offer is! SleepOffer || button != null || live.listing != null || live.options.open || live.dial.open;
    _prompt.classList.toggle('selected', !_prompt.concealed);
    live.page.root.classList.toggle('has-bar', visible);
  }

  void pause() {
    unawaited(player.pause());
    _showPause();
  }

  void toggle() {
    unawaited(player.togglePause());
    _showPause();
  }

  /// A list beside it gives the highlight back to where it came from.
  void _showPause() => show(select: live.options.open ? button : LiveButton.pause);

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
    if (!_prompt.concealed && (key == Key.ok || key == Key.back)) {
      return key == Key.ok ? unawaited(player.acceptOffer()) : player.dismissOffer();
    }
    switch (key) {
      case Key.back:
        if (button != null && !player.hasFailed) return hide();
        live.stop();
      case Key.up || Key.down:
        if (button == null || button == LiveButton.pause && key == Key.up || player.hasFailed) {
          show();
          live.browse(guideMode: false, narrow: true);
        } else if (key == Key.up) {
          show(select: LiveButton.pause);
        } else if (button == LiveButton.pause) {
          show(select: LiveButton.channels);
        }
      case Key.left || Key.right:
        final right = key == Key.right;
        if (button == null || button == LiveButton.pause) {
          final profile = live.session.profile;
          wind(right ? profile.skipForwardLength : -profile.skipBackLength);
        } else {
          final options = buttons.keys.where((key) => key != LiveButton.pause).toList();
          final index = options.indexOf(button!) + (right ? 1 : -1);
          show(select: options[index.clamp(0, options.length - 1)]);
        }
      case Key.ok:
        switch (button) {
          case null:
            show(select: LiveButton.pause);
          case LiveButton.pause:
            toggle();
          case LiveButton.channels:
            show();
            live.browse(guideMode: false, narrow: true);
          case LiveButton.guide:
            live.browse(guideMode: true);
          case LiveButton.number:
            live.dial.pad();
          case LiveButton.last:
            if (watch.previous case final previous?) tune(previous);
          case LiveButton.favorite:
            live.options.favorite(channel, isWanted: !favorite);
          case LiveButton.record:
            final programme = live.guide.lookAt(channel.id!, watch.shownAt).now.programme;
            if (programme == null) return;
            final actions = live.onTv.recording(programme);
            if (actions.length == 1) return actions.single.choose();
            if (actions.isNotEmpty) _ActionMenu(live.page, programme.name).offer(actions);
          case LiveButton.more:
            more();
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

  bool favorite = false;
  late final info = _Information(live.page.root, live.session);

  void more() {
    bool isHere() => player.canSelectTracks && playback.state.value.item?.id == channel.id;
    _Option tracks(String name, MediaStreamType type, String icon) =>
        _option(name, () => isHere() ? live.options.showTracks(live.session, type) : null, icon: icon);
    final PlaybackState(:audioStreams, :subtitleStreams) = playback.state.value;
    live.options.more(
      first: [
        if (isHere() && audioStreams.isNotEmpty) tracks(t('audio'), MediaStreamType.audio, 'audio'),
        if (isHere() && subtitleStreams.isNotEmpty) tracks(t('subtitles'), MediaStreamType.subtitle, 'subtitles'),
      ],
    );
  }

  String _failure() {
    final error = player.state.value.failure;
    if (error != null) return problem(error);
    return _explainPlayer(
      playback.state.value.problem,
      otherwise: hasPlayed ? t('live_stopped') : t('player_error_channel'),
    );
  }

  void draw() {
    _showOffer();
    if (live.strip != this || live.listing?.narrow == false || live.dial.open) return;
    if (live.options.open) {
      if (!player.hasFailed) return;
      live.options.clear();
      button = LiveButton.retry;
    }
    info.update();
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
    if (!live.guide.isBusy) unawaited(live.guide.loadNext([channel.id!], at));
    _planMark(title, programme?.plan);
    _write(title, programme?.name ?? (showing.now.isLoaded ? t('no_guide') : ''));
    final now = live.now;
    final times = programme == null ? null : (start: programme.start, end: programme.end);
    final span = TimelineSpan.of(playback, now: now, programme: times);
    final first = current && player.canSeek ? span.shareOf(Duration.zero) : 0.0;
    final fraction = programme?.progressAt(at) ?? span.shareOf(playback.position.value);
    progress.style.transform = 'translateX(${first * 100}%) scaleX(${(fraction - first).clamp(0, 1)})';
    marker.style.transform = 'translateX(${fraction * 100}%)';
    final behind = current && (watch.isBehind || paused);
    stateIcon.className = 'state glyph ${paused ? 'pause' : 'play'}';
    _write(start, programme == null ? formatClock(playback.position.value) : liveTime(programme.start));
    _write(
      end,
      behind
          ? '-${formatClock(watch.behind)}'
          : programme == null
          ? t('live')
          : liveTime(programme.end),
    );
    _write(clock, liveTime(now));
    _write(next, liveFacts(programme, showing.next, live.session.liveTv.settings));
    _write(
      message,
      failed
          ? _failure()
          : windingFailed
          ? t('live_cannot_wind')
          : '',
    );
    _fins.concealed = failed || !state.isStalled && (playing || paused);
    final choices = liveButtons(
      failed: failed,
      previous: watch.previous != null,
      behind: behind,
      favorite: channel.canFavorite,
      record:
          programme != null &&
          recordingActions(
            programme,
            now: now,
            canRecord: live.session.liveTv.canRecord,
          ).any((action) => action == RecordingAction.record || action == RecordingAction.stop),
    );
    if (button != null && !choices.contains(button)) button = choices.first;
    final stop = programme?.isRecordingAt(live.now) ?? false;
    final last = watch.previous;
    final stateKey = (last?.id, favorite, stop, failed, behind, choices.length);
    if (layout != stateKey || !choices.every(buttons.containsKey)) {
      layout = stateKey;
      buttons.clear();
      actions.textContent = '';
      for (final command in choices) {
        if (command == LiveButton.pause) {
          buttons[command] = timeline;
          continue;
        }
        final (icon, name) = switch (command) {
          LiveButton.channels => ('channels', t('channels')),
          LiveButton.guide => ('guide', t('guide')),
          LiveButton.number => ('number', t('channel_number')),
          LiveButton.last => ('lastChannel', last?.name ?? t('last_channel')),
          LiveButton.record => stop ? ('stop', t('recording_stop')) : ('record', t('record')),
          LiveButton.favorite => favorite ? ('favorite', t('favorite_remove')) : ('favoriteBorder', t('favorite_add')),
          LiveButton.more => ('more', t('more')),
          LiveButton.live => ('now', t('go_to_live')),
          LiveButton.retry => ('replay', t('try_again')),
          LiveButton.pause => throw StateError('timeline'),
        };
        final symbol = command == LiveButton.favorite || command == LiveButton.number;
        final control = buttons[command] = add(actions, symbol ? 'button symbol live-$icon' : 'button live-$icon')
          ..title = name;
        add(control, 'glyph $icon');
        if (!symbol) add(control, 'tool-label', name);
      }
    }
    if (live.listing == null) live.page.select(buttons[button]);
  }

  void remove() {
    for (final cancel in updates) {
      cancel();
    }
    rest?.cancel();
    tick.cancel();
    info.hide();
    _fins.remove();
    _prompt.remove();
    live.page.root.classList.remove('has-bar');
    root.remove();
  }
}
