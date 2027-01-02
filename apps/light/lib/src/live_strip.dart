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
        // A group can go on with something else, which has a page of its own.
        if (item == null && !player.isIdle) return;
        // The time to sleep has come, or somebody has ended it from elsewhere.
        if (item == null) return live.stop();
        if (item.id != channel.id) _change(item);
      }),
      player.offer.listen((offer) {
        offers.hear(offer);
        _settle();
      }),
      player.state.listen((_) => draw()),
      playback.state.listen((_) => draw()),
      _timeOver.dispose,
      _tellSilence(live.page.app, playback),
    ];
    tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      unawaited(player.tick());
      draw();
    });
  }

  final _LivePage live;
  BaseItemDto channel;
  late final _timeOver = _TimeOver(live.page, live.session);
  LiveWatch get watch => live.session.watching;
  QueuePlayer get player => live.session.player;
  Playback get playback => player.playback;
  late final web.HTMLElement root, icon, station, clock, title, progress, next, message, actions;
  late final _fins = _waitingPicture(live.page);
  late final offers = _Offers(live.page, live.session, onAge: _settle);
  late final badge = _GroupBadge(
    live.page,
    live.session,
    hasControls: () => visible,
    hasRoom: () => live.listing == null && !info.isShown,
  );
  late final web.HTMLElement timeline, stateIcon, start, end, marker;
  Record? layout;
  late final List<Action> updates;
  late final Timer tick;
  Timer? rest;
  bool hasPlayed = false;
  bool windingFailed = false;
  bool visible = true;
  LiveButton? button;
  LiveButton? _last;

  /// The one that the others have moved along for.
  web.HTMLElement? _brought;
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
    if (select != null && select != LiveButton.pause) _last = select;
    rest?.cancel();
    rest = Timer(delay('controlsTimeout'), () {
      if (live.listing != null || live.options.open || live.dial.open || !live.page._isInFront) return;
      if (_isPlaying) hide();
    });
    draw();
  }

  void hide() {
    visible = false;
    button = _last = _brought = null;
    actions.style.transform = '';
    _fins.concealed = true;
    root.style.display = 'none';
    if (live.listing == null && !live.dial.open) live.page.select(null);
    _settle();
  }

  bool get _isPlaying => playback.state.value.phase == PlaybackPhase.playing && !player.hasFailed;

  /// What is offered has the remote as long as nothing else is over the picture.
  void _settle() {
    if (live.strip != this) return;
    offers.show(isWanted: true);
    final isBare = !visible && live.listing == null && !live.options.open && !live.dial.open;
    isBare ? offers.enter() : offers.leave();
    live.page.root.classList.toggle('has-bar', visible);
    badge.draw();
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
    if (offers.isIn && key == Key.back) return player.dismissOffer();
    if (offers.isIn && offers.press(key)) return;
    switch (key) {
      case Key.back:
        visible && _isPlaying ? hide() : live.stop();
      case Key.up || Key.down:
        if (button == null || button == LiveButton.pause && key == Key.up || player.hasFailed) {
          show();
          live.browse(guideMode: false, narrow: true);
        } else if (key == Key.up) {
          show(select: LiveButton.pause);
        } else if (button == LiveButton.pause) {
          show(select: buttons.containsKey(_last) ? _last : buttons.keys.elementAt(1));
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
            final programme = _programme;
            if (programme == null) return;
            final actions = live.onTv.recording(programme);
            if (actions.length == 1) return actions.single.choose();
            if (actions.isNotEmpty) _ActionMenu(live.page, programme.name).offer(actions);
          case LiveButton.fromStart:
            if (_programme case final programme?) {
              live.page.app.fromBeginning(live.session, programme, live.returnToList, show);
            }
          case LiveButton.audio:
            live.options.showTracks(live.session, MediaStreamType.audio);
          case LiveButton.subtitles:
            live.options.showTracks(live.session, MediaStreamType.subtitle);
          case LiveButton.more:
            live.options.more();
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

  /// The one on the screen.
  Programme? get _programme => live.guide.lookAt(channel.id!, watch.shownAt).now.programme;

  String _failure() {
    final error = player.state.value.failure;
    if (error != null) return problem(error);
    return _explainPlayer(
      playback.state.value.problem,
      otherwise: hasPlayed ? t('live_stopped') : t('player_error_channel'),
    );
  }

  void draw() {
    _settle();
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
    final isOn = current && state.item?.id == channel.id;
    final playing = isOn && state.phase == PlaybackPhase.playing;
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
    final stop = programme?.isRecordingAt(now) ?? false;
    final choices = liveButtons(
      failed: failed,
      previous: watch.previous != null,
      behind: current && watch.isBehind,
      isRecording: stop,
      audio: isOn && state.audioStreams.length > 1,
      subtitles: isOn && state.subtitleStreams.isNotEmpty,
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
    final last = watch.previous;
    final stateKey = (last?.id, favorite, stop, choices.join());
    if (layout != stateKey) {
      layout = stateKey;
      buttons.clear();
      actions
        ..textContent = ''
        ..style.transform = '';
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
          LiveButton.live => ('liveTv', t('go_to_live')),
          LiveButton.fromStart => ('replay', t('watch_from_start')),
          LiveButton.audio => ('audio', t('audio')),
          LiveButton.subtitles => ('subtitles', t('subtitles')),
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
    final lit = buttons[button];
    if (live.listing == null) live.page.select(lit);
    if (lit == null || lit == timeline || lit == _brought) return;
    _brought = lit;
    _moveAlong(actions, lit, room: actions.clientWidth, length: actions.scrollWidth);
  }

  void remove() {
    for (final cancel in updates) {
      cancel();
    }
    rest?.cancel();
    tick.cancel();
    info.hide();
    _fins.remove();
    offers.dispose();
    badge.dispose();
    if (live.page.app._stage == live) live.page.app._stage = null;
    live.page.root.classList.remove('has-bar');
    root.remove();
  }
}
