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
  _LivePage(this.page, this.session) {
    cursor.fit(rows: LiveWindow.rows.toDouble());
    final keys = session.platform.playing;
    final end = PageEnd.instance.ends.listen((_) => stop(hidden: true));
    final digits = keys.digits.listen(dial.type);
    final controls = keys.presses.listen(_control);
    final keyboard = _keyboard.toJS;
    web.document.addEventListener('keydown', keyboard);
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
    page.press = _press;
    page.onHide = () => stop(hidden: true);
    page.leave = () {
      for (final cancel in updates) {
        cancel();
      }
      refresh.cancel();
      digits.cancel();
      controls.cancel();
      end.cancel();
      web.document.removeEventListener('keydown', keyboard);
      dial.close();
      listing?.remove();
      cursor.dispose();
      strip?.remove();
      if (strip != null) session.player.stop();
    };
    browse(guideMode: false);
    session.liveTv.getGuideEnd().then((end) => cursor.end = end).ignore();
  }

  final Page page;
  final Session session;
  Guide get guide => session.guide;
  DateTime get now => session.liveTv.now();
  late final cursor = GuideCursor(guide: guide, now: session.liveTv.now);
  late final dial = _LiveDial(this);
  _Listing? listing;
  _LiveStrip? strip;
  bool wasGuide = false;

  void _keyboard(web.KeyboardEvent event) {
    final code = event.keyCode;
    if (code >= 48 && code <= 57 || code >= 96 && code <= 105) {
      if (!event.repeat) dial.type('${code >= 96 ? code - 96 : code - 48}');
    } else if (event.key == '.' || event.key == '-') {
      dial.type('-');
    } else if (code == 33 || code == 34) {
      _step(code == 33 ? 1 : -1);
    } else if (code == 36 && listing != null && !dial.open) {
      listing!.now();
    } else {
      return;
    }
    event.preventDefault();
  }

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
      case ControlPress(button: ControlButton.next):
        _step(1);
      case ControlPress(button: ControlButton.previous):
        _step(-1);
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
        strip?.wind(by);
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

  void browse({required bool guideMode}) {
    listing?.remove();
    strip?.hide();
    final list = listing = _Listing(this, guideMode);
    if (strip?.channel case final channel?) {
      list.goTo(channel);
    } else {
      list.draw(refresh: true);
    }
  }

  void dismiss() {
    listing?.remove();
    listing = null;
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
    unawaited(session.player.stop());
    if (listing == null) browse(guideMode: wasGuide);
    listing!.goTo(playing.channel);
  }
}
