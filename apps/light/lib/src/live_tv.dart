part of 'pages.dart';

extension LiveTvPages on App {
  Future<void> offerLive(Session session, Page page, void Function(Place) show) async {
    if (session.profile.policy?.enableLiveTvAccess != true || !session.profile.canPlayMedia) return;
    try {
      final first = await session.client.liveTv.getLiveTvChannels(
        limit: 1,
        addCurrentProgram: false,
        enableImages: false,
        enableUserData: false,
      );
      if (page.active && first.items.isNotEmpty) {
        show((name: t('live_tv'), open: (back) => _channels(session, back)));
      }
    } on ApiException {
      // The rows on Home can still be used.
    }
  }

  void onAir(Session session, BaseItemDto programme, Action back) {
    load(() => session.liveTv.getChannel(programme.channelId!), (channel) {
      final show = Programme.of(programme);
      final live = _LivePage(open('live-tv', back), session, fromCard: true);
      if (show != null && !show.isOnAt(live.now)) {
        live.listing!.details(channel, show);
      } else {
        live.tune(channel);
      }
    }, back);
  }

  void _channels(Session session, Action back) {
    final guide = session.guide..refreshChannels();
    load(() => guide.channels.value.take(1), (first) {
      if (first.isEmpty && guide.filter.value == ChannelFilter.all) {
        menu('failure', t('channels_none'), back).button(t('back'), back);
      } else {
        _LivePage(open('live-tv', back), session);
      }
    }, back);
  }
}

class _LivePage {
  _LivePage(this.page, this.session, {this.fromCard = false}) {
    final refresh = Timer.periodic(delay('guideTick'), (_) {
      cursor.tick();
      listing?.draw(refresh: true);
    });
    Action? stopRows;
    void listen() {
      stopRows?.call();
      final channels = guide.channels.value;
      stopRows = channels.revision.listen((_) => listing?.draw(refresh: true));
      unawaited(channels.ensure(0));
    }

    listen();
    final updates = [
      // A new order can move the channel after its page has finished loading.
      cursor.place.listen((place) {
        scheduleMicrotask(() {
          if (page.active && listing?.drawn != place && cursor.place.value == place) listing?.draw();
        });
      }),
      guide.channels.listen((_) {
        listen();
        listing?.draw(refresh: true);
      }),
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
      ..hold = () {
        listing?.hold();
      }
      ..repeat = (key) {
        final list = listing;
        if (!dial.open && !options.open && list != null && !list.bar && !list.inTools) {
          if (key == Key.up && cursor.place.value.row == 0) return;
          if (key == Key.left && list.guideMode && !(cursor.cell?.start.isAfter(cursor.earliest) ?? false)) return;
        }
        _press(key);
      }
      ..control = _control
      ..onChannel = _step
      ..onDigit = (digit) {
        if (!options.open && listing?.panel == null) dial.type(digit);
      }
      ..onHome = () {
        if (!dial.open && !options.open) listing?.now();
      };
    page.onHide = () => stop(hidden: true);
    page.leave = () {
      for (final cancel in updates) {
        cancel();
      }
      stopRows?.call();
      refresh.cancel();
      options.dispose();
      dial.close();
      listing?.remove();
      cursor.dispose();
      strip?.remove();
      if (strip != null) unawaited(session.stop());
    };
    browse(guideMode: session.liveTv.settings.landing.value != LiveTvTab.channels, bar: page.bar?.focused == true);
    session.liveTv.getGuideEnd().then((end) => cursor.end = end).ignore();
  }

  final bool fromCard;
  final Page page;
  final Session session;
  Guide get guide => session.guide;
  DateTime get now => session.liveTv.now();
  late final cursor = GuideCursor(guide: guide, now: session.liveTv.now);
  late final options = _LiveOptions(this);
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

  late final dial = _LiveDial(this);
  _Listing? listing;
  _LiveStrip? strip;
  bool wasGuide = false;

  void _press(Key key) {
    if (strip != null) session.player.noteActivity();
    if (options.open) return options.press(key);
    if (dial.open) return dial.press(key);
    if (listing case final list?) return list.press(key);
    strip?.press(key);
  }

  void _control(ControlRequest request) {
    if (request case ControlPress(button: ControlButton.stop)) return stop();
    if (dial.open || options.open) return;
    switch (request) {
      case ControlPress(button: ControlButton.play || ControlButton.playPause) when listing != null:
        final channel = guide.channels.value[cursor.place.value.row];
        if (channel != null) tune(channel, playKey: true);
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
      if (list.panel != null) return;
      cursor.moveBy(-by * (list.guideMode ? cursor.rows.floor() : 6));
      list.draw();
    } else {
      strip?.step(by);
    }
  }

  void browse({required bool guideMode, bool bar = false, bool narrow = false}) {
    page.root.classList.toggle('tuned', strip != null);
    cursor.fit(
      rows: guideMode
          ? (heightOf('canvas') -
                    size('topBar') -
                    size('navHeight') -
                    size('buttonGap') -
                    size('guideBand') -
                    size('guideHeader')) /
                size('guideRow')
          : narrow
          ? 7
          : 6,
      span: span,
    );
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

  void tune(BaseItemDto channel, {bool playKey = false}) {
    if (listing != null) {
      if (strip == null) wasGuide = listing!.guideMode;
      dismiss();
    }
    final same = strip?.channel.id == channel.id && !session.player.hasFailed;
    final playing = strip ??= _LiveStrip(this, channel);
    playing.tune(channel);
    if (same && playKey) playing.toggle();
  }

  void stop({bool hidden = false}) {
    final playing = strip;
    if (playing == null) return;
    dial.close();
    options.clear();
    playing.remove();
    strip = null;
    // Suspend starts the parting report. Clear the queue now too, cancelling
    // any channel key still waiting for the remote to fall quiet.
    if (hidden) unawaited(session.playback.suspend());
    unawaited(session.stop());
    if (fromCard && !hidden) return page.back();
    if (listing == null || listing!.narrow) browse(guideMode: wasGuide);
    page.root.classList.remove('tuned');
    listing!.goTo(playing.channel);
  }
}
