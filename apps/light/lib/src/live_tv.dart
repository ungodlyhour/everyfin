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
      if (first.isEmpty) {
        menu('failure', t('channels_none'), back).button(t('back'), back);
      } else {
        _LivePage(open('live-tv', back), session);
      }
    }, back);
  }
}

String _channelName(BaseItemDto channel) => [?channel.channelNumber, ?channel.name].join('   ');

class _LivePage {
  _LivePage(this.page, this.session, {this.fromCard = false}) {
    final refresh = Timer.periodic(const Duration(seconds: 15), (_) {
      cursor.tick();
      listing?.draw(refresh: true);
    });
    final updates = [
      guide.channels.value.revision.listen((_) => listing?.draw(refresh: true)),
      guide.revision.listen((_) {
        listing?.draw(refresh: true);
        strip?.draw();
      }),
    ];
    page
      ..press = _press
      ..control = _control
      ..onChannel = _step
      ..onDigit = dial.type
      ..onHome = () {
        if (!dial.open) listing?.now();
      };
    page.onHide = () => stop(hidden: true);
    page.leave = () {
      for (final cancel in updates) {
        cancel();
      }
      refresh.cancel();
      dial.close();
      listing?.remove();
      cursor.dispose();
      strip?.remove();
      if (strip != null) unawaited(session.stop());
    };
    browse(guideMode: true, bar: page.bar?.focused == true);
    session.liveTv.getGuideEnd().then((end) => cursor.end = end).ignore();
  }

  final bool fromCard;
  final Page page;
  final Session session;
  Guide get guide => session.guide;
  DateTime get now => session.liveTv.now();
  late final cursor = GuideCursor(guide: guide, now: session.liveTv.now);
  late final dial = _LiveDial(this);
  _Listing? listing;
  _LiveStrip? strip;
  bool wasGuide = false;

  void _press(Key key) {
    if (strip != null) session.player.noteActivity();
    if (dial.open) return dial.press(key);
    if (listing case final list?) return list.press(key);
    strip?.press(key);
  }

  void _control(ControlRequest request) {
    if (request case ControlPress(button: ControlButton.stop)) return stop();
    if (dial.open) return;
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
    if (dial.open) return;
    if (listing case final list?) {
      list.press(by > 0 ? Key.down : Key.up);
    } else {
      strip?.step(by);
    }
  }

  void choose(BaseItemDto channel) {
    if (listing == null) return tune(channel);
    listing!.goTo(channel);
  }

  void browse({required bool guideMode, bool bar = false}) {
    page.root.classList.remove('tuned');
    cursor.fit(rows: guideMode ? LiveWindow.rows.toDouble() : 6, span: _Listing.span);
    listing?.remove();
    strip?.hide();
    final list = listing = _Listing(this, guideMode)..bar = bar;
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
      wasGuide = listing!.guideMode;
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
    playing.remove();
    strip = null;
    // Suspend starts the parting report. Clear the queue now too, cancelling
    // any channel key still waiting for the remote to fall quiet.
    if (hidden) unawaited(session.playback.suspend());
    unawaited(session.stop());
    if (fromCard && !hidden) return page.back();
    if (listing == null) browse(guideMode: wasGuide);
    listing!.goTo(playing.channel);
  }
}
