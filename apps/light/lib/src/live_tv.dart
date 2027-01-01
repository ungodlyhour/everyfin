part of 'pages.dart';

extension LiveTvPages on App {
  /// The bar keeps Live TV while Home loads again. A new answer counts the next time.
  Place livePlace(Session session) => (
    id: session.liveLibraryId ?? 'live_tv',
    name: t('live_tv'),
    open: (back) => _LivePlaces(this, session, back).start(),
  );

  /// The place from last time goes once the server says that there are no channels.
  Future<void> offerLive(Session session, Page page, Places places) async {
    if (session.profile.policy?.enableLiveTvAccess != true || !session.profile.canPlayMedia)
      return places.showLive(null);

    if (session.hasChannels) places.showLive(livePlace(session));
    try {
      final first = await session.client.liveTv.getLiveTvChannels(
        limit: 1,
        addCurrentProgram: false,
        enableImages: false,
        enableUserData: false,
      );
      session.hasChannels = first.items.isNotEmpty;
      if (page.root.isConnected) places.showLive(session.hasChannels ? livePlace(session) : null);
    } on ApiException {
      // The rows on Home can still be used.
    }
  }

  void onAir(Session session, BaseItemDto item, Action back) {
    final show = Programme.of(item);
    if (show == null || !show.isOnAt(session.liveTv.now())) return programme(session, item.id!, back);
    watchShow(session, show, back);
  }

  /// Shows the channel that [show] is on. One that is being recorded can also be seen from its beginning, which this is
  /// [isAsking] about.
  void watchShow(Session session, Programme show, Action back, {bool isAsking = true}) {
    if (session.usesSimpleHome) return onAirSimply(session, show, back, liveOnly: !isAsking);
    load(() => session.liveTv.getChannel(show.channelId), (channel) {
      _LivePage(open('live-tv', back), session, fromCard: true).tune(channel, show: show, liveOnly: !isAsking);
    }, back);
  }

  /// Its tabs and tools are there at once, and the channels as soon as they come.
  void _channels(Session session, Action back, _LivePlaces sections, LiveTvTab tab, bool preview) {
    session.guide.refreshChannels();
    _LivePage(open('live-tv', back), session, sections: sections, tab: tab, preview: preview);
  }
}

class _LivePage implements _Stage {
  _LivePage(
    this.page,
    this.session, {
    this.fromCard = false,
    this.sections,
    LiveTvTab tab = LiveTvTab.guide,
    bool preview = false,
  }) {
    final refresh = Timer.periodic(delay('guideTick'), (_) => follow());
    Action? stopRows;
    void listen() {
      stopRows?.call();
      final channels = guide.channels.value;
      stopRows = channels.revision.listen((_) => listing?.draw(refresh: true));
      unawaited(channels.ensure(0));
    }

    listen();
    final updates = [
      if (sections case final sections?) sections.follow((section) => listing?.append(section)),
      // A new order can move the channel after its page has finished loading.
      cursor.place.listen((place) {
        scheduleMicrotask(() {
          if (page.active && listing?.drawn != place && cursor.place.value == place) listing?.draw();
        });
      }),
      session.playback.state.listen((state) {
        if (state.phase == PlaybackPhase.playing) _isAway = false;
      }),
      guide.channels.listen((_) {
        listen();
        listing?.draw(refresh: true);
      }),
      session.library.revision.listen((_) => noteHeart()),
      for (final setting in session.liveTv.settings.lookSettings)
        setting.listen((_) {
          if (listing case final list?) {
            list.look++;
            list.draw(refresh: true);
          }
        }),
      guide.revision.listen((_) {
        listing?.draw(refresh: true);
        strip?.draw();
      }),
    ];
    page
      ..press = _press
      ..isBegun = (() => strip != null || dial.open || options.open)
      ..hold = () {
        listing?.hold();
      }
      ..repeat = (key) {
        final list = listing;
        if (!dial.open && !options.open && list != null && list.isOnRows) {
          if (key == Key.up && cursor.place.value.row == 0) return;
          if (key == Key.left && list.guideMode && !(cursor.cell?.start.isAfter(cursor.earliest) ?? false)) return;
        }
        _press(key);
      }
      ..control = _control
      ..controlBelow = _steer
      ..lit = (() => listing == null ? null : guide.channels.value[cursor.place.value.row])
      ..onChannel = _step
      ..onDigit = (digit) {
        if (!options.open) dial.type(digit);
      }
      ..onHome = () {
        if (!dial.open && !options.open) listing?.now();
      };
    page.onHide = _hide;
    page.onShow = () {
      follow();
      if (listing == null) strip?.show(select: strip?.button);
      if (_isAway) unawaited(session.resume());
    };
    page.leave = () {
      for (final cancel in updates) {
        cancel();
      }
      stopRows?.call();
      refresh.cancel();
      options.clear();
      dial.close();
      listing?.remove();
      cursor.dispose();
      strip?.remove();
      if (strip != null) unawaited(session.stop());
    };
    page.enterContent = () {
      if (listing?.bar == true) listing!.press(Key.ok);
    };
    page.root.classList.toggle('passed', fromCard);
    browse(guideMode: tab == LiveTvTab.guide, bar: preview || page.bar?.focused == true);
    session.liveTv.getGuideEnd().then((end) => cursor.end = end).ignore();
  }

  final _LivePlaces? sections;
  final bool fromCard;
  @override
  final Page page;
  @override
  bool get isForChannels => true;
  final Session session;
  Guide get guide => session.guide;
  DateTime get now => session.liveTv.now();
  late final cursor = GuideCursor(guide: guide, now: session.liveTv.now);
  late final options = _LiveOptions(this);
  late final onTv = _OnTv(page, session, returnToList, onChange: () {}, live: this);
  int get guideWidth => widthOf('canvas') - size('gutter') + size('guideGutter') - size('station');
  late final span = _span();

  Duration _span() {
    if (session.platform.canExit || session.platform.playing.player is AvPlayer) return guideSpan;
    // Desktop GuideMetrics.spanFor fits as many whole half hours as the usual name allows.
    final sample = add(page.root, 'guide-sample', guideSample);
    final width = sample.offsetWidth + 2 * size('guideInset') + size('guideGap');
    sample.remove();
    return guideStep * (guideWidth ~/ width).clamp(2, guideWidth);
  }

  late final _LiveDial dial = _LiveDial(
    page,
    session,
    isWatching: () => listing == null || dial.keys != null && !listing!.guideMode,
    tune: tune,
    goTo: (channel) => listing?.goTo(channel),
    closed: () {
      listing?.draw();
      if (listing == null) strip?.show(select: strip?.button);
    },
  );
  _Listing? listing;
  _LiveStrip? strip;
  bool wasGuide = false;

  /// What is over goes, also for whoever comes back hours later.
  void follow() {
    if (guide.channels.value.failure != null) unawaited(guide.channels.value.retry(0));
    cursor.tick();
    listing?.draw(refresh: true);
  }

  void _press(Key key) {
    if (strip != null) session.player.noteActivity();
    if (options.open) return options.press(key);
    if (dial.open) return dial.press(key);
    if (listing case final list?) return list.press(key);
    strip?.press(key);
  }

  void _control(ControlRequest request) {
    if (!request.isPlay || listing?.isOnRows != true || dial.open || options.open) return _steer(request);
    final channel = guide.channels.value[cursor.place.value.row];
    if (channel != null) tune(channel, playKey: true);
  }

  /// What the keys do with the channel that is on, whatever lies over it.
  void _steer(ControlRequest request) {
    switch (request) {
      case ControlPress(button: ControlButton.stop):
        stop();
      case ControlPress(button: ControlButton.play):
        if (strip != null) session.player.unpause();
      case ControlPress(button: ControlButton.pause):
        strip?.pause();
      case ControlPress(button: ControlButton.playPause):
        strip?.toggle();
      case ControlSkip(:final by):
        strip?.wind(session.step(by));
      default:
        break;
    }
  }

  void _step(int by) {
    if (dial.open || options.open) return;
    if (listing case final list?) {
      if (!list.isOnRows) return;
      cursor.moveBy(-by * cursor.rows.floor());
      list.draw();
    } else {
      strip?.step(by);
    }
  }

  void browse({required bool guideMode, bool bar = false, bool narrow = false}) {
    page.root.classList.toggle('tuned', strip != null);
    // The rest of the page is for the rows. See live.css.
    final above = narrow
        ? size('gap') + size('smallGap')
        : size('navHeight') +
              size('buttonGap') +
              (guideMode ? size('guideBand') + size('guideHeader') : size('navHeight') + size('listTop'));
    final room = heightOf('canvas') - size('topBar') - above;
    cursor.fit(rows: guideMode ? room / size('guideRow') : (room ~/ size('channelRow')).toDouble(), span: span);
    listing?.remove();
    if (!narrow) strip?.hide();
    final list = listing = _Listing(this, guideMode, narrow: narrow, bar: bar);
    if (strip?.channel case final channel?) {
      list.goTo(channel);
    } else {
      list.draw(refresh: true);
    }
  }

  void dismiss() {
    listing?.remove();
    listing = null;
    page.root.classList.add('tuned');
    page.select(null);
    strip?.show();
  }

  void tune(BaseItemDto channel, {bool playKey = false, Programme? show, bool liveOnly = false}) {
    final current =
        show ??
        guide.lookAt(channel.id!, now).now.programme ??
        (channel.currentProgram == null ? null : Programme.of(channel.currentProgram!));
    if (!liveOnly && current != null && current.isRecordingAt(now)) {
      void watch() => tune(channel, liveOnly: true);
      return _ask(
        page,
        current.name,
        detail: t('recording_running'),
        answers: [
          (t('watch_live'), watch),
          (t('watch_from_start'), () => page.app.fromBeginning(session, current, returnToList, watch)),
        ],
        onBack: fromCard && strip == null ? page.back : null,
      );
    }
    if (session.isDirected) return page.app.othersFor(session).play(page.back, (player) => player.play(channel));
    if (listing != null) {
      if (strip == null) wasGuide = listing!.guideMode;
      dismiss();
    }
    final same = strip?.channel.id == channel.id && !session.player.hasFailed;
    page.root.classList.remove('passed');
    final playing = _stand(channel);
    playing.tune(channel);
    if (same && playKey) playing.toggle();
  }

  _LiveStrip _stand(BaseItemDto channel) {
    page.app._stage = this;
    return strip ??= _LiveStrip(this, channel);
  }

  /// For a channel that is on already.
  void adopt(BaseItemDto channel) {
    dismiss();
    page.root.classList.remove('passed');
    _stand(channel)._change(channel);
  }

  @override
  bool giveWay() {
    final channel = _close();
    if (!fromCard) _browseAgain(channel);
    return !fromCard;
  }

  /// Returns what was on.
  BaseItemDto _close() {
    final playing = strip!;
    dial.close();
    options.clear();
    playing.remove();
    strip = null;
    _isAway = false;
    playing._timeOver.end();
    return playing.channel;
  }

  void _browseAgain(BaseItemDto channel) {
    browse(guideMode: listing == null || listing!.narrow ? wasGuide : listing!.guideMode);
    page.root.classList.remove('tuned');
    listing!.goTo(channel);
  }

  @override
  void checkWait() {
    final isLeftBehind = _isAway && session.group.value == null;
    if (isLeftBehind || session.player.isIdle && !session.isComingAlong) stop();
  }

  /// Out of sight since the channel last played.
  bool _isAway = false;

  /// Gives the tuner back. A group has the channel again for whoever returns to it.
  void _hide() {
    if (strip == null || session.group.value == null) return stop(hidden: true);
    _isAway = true;
    session.suspend();
  }

  void returnToList() {
    if (sections == null) return page.back();
    sections!.show(listing?.guideMode == false ? LiveTvTab.channels : LiveTvTab.guide, false);
  }

  void stop({bool hidden = false}) {
    if (strip == null) return;
    final channel = _close();
    // Suspend starts the parting report. Clear the queue now too, cancelling
    // any channel key still waiting for the remote to fall quiet.
    if (hidden) unawaited(session.playback.suspend());
    unawaited(session.stop());
    // Somebody can be on another page, which the channel was on below.
    if (fromCard && !hidden) return page.whenInFront(page.back);
    _browseAgain(channel);
  }
}
