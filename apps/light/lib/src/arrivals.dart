part of 'pages.dart';

/// Says what has come of what this person asked for, whichever page is open. It waits for a film to pause or to end.
class _Arrivals {
  _Arrivals(this._app, this.session) {
    final Outside(:seerr) = session.outside;
    _stops = [
      _news.revision.listen((_) => check()),
      session.preferences.announcesArrivals.listen((_) => check()),
      _app.saver.idle.isIdle.listen((_) => check()),
      seerr.state.listen((_) => check()),
      seerr.moves.listen((_) => _dismiss()),
    ];
    _news.start(seen: !_app.away);
  }

  static const _subject = 'arrivals';

  final App _app;
  final Session session;
  RequestNews get _news => session.outside.news;
  late final List<Action> _stops;
  bool _followsPlayer = false;

  void hide() => _news.hide();

  void show() {
    _news.show();
    check();
  }

  void close() {
    for (final stop in _stops) {
      stop();
    }
    _news.stop();
    _dismiss();
  }

  void _dismiss() => _app.toasts.remove(_subject);

  bool get _isPlaying => session.hasVideo && session.isMoving && !session.player.playback.isPaused.value;

  bool get _isDark => _app.saver.idle.isIdle.value && _app.saver.device.screensaver.value == ScreensaverKind.black;

  bool get _canTell =>
      !_app.away &&
      _app.session == session &&
      !session.usesSimpleHome &&
      session.preferences.announcesArrivals.value &&
      session.outside.isOn &&
      !_isDark &&
      !_isPlaying;

  void check() {
    if (!_followsPlayer && session.hasPlayer) {
      _followsPlayer = true;
      final player = session.player;
      _stops.addAll([
        player.state.listen((_) => check()),
        player.playback.state.listen((_) => check()),
        player.playback.isPaused.listen((_) => check()),
      ]);
    }
    if (!_canTell) return _dismiss();

    final arrivals = _news.pending;
    if (arrivals.isEmpty) return;
    final (:title, :text) = describeNews(
      arrivals,
      isOnHome: session.preferences.hasHomeRequests.value,
      today: session.platform.clock.now(),
    );
    final message = _app.toasts.show(text, title: title, subject: _subject, time: 'arrivalDuration');
    final cover = add(message, 'arrival-cover');
    message.insertBefore(cover, message.firstChild);
    add(cover, 'placeholder glyph movie');
    if (arrivals.first.item.poster case final art?) {
      picture(cover, art, session, pixels(widthOf('arrivalPicture')), pixels(heightOf('arrivalPicture')));
    }
    _news.told(arrivals);
  }
}
