part of 'pages.dart';

/// Why the music stopped: describeMusicFailure in the client.
String _explainMusic(Session session) => switch (session.player.state.value.failure) {
  final failure? && (PlaybackNotAllowed() || ServerUnreachable()) => problem(failure),
  null => _explainPlayer(session.playback.state.value.problem, otherwise: t('music_error_unplayable')),
  _ => t('music_error_unplayable'),
};

/// The music of a person on whatever page is open. Its sign is in the corner there, and OK on that opens what plays.
class MusicStrip {
  MusicStrip(this.app, this.session) : page = app.current! {
    _stops = [
      session.listening.song.listen((_) => _onSong()),
      session.listening.starts.listen((_) => _onStart()),
      session.listening.notices.listen(_tell).cancel,
      session.playback.notices.listen(_onPlayback).cancel,
      session.playback.state.listen((_) => update()),
      session.listening.lyrics.listen((_) => update()),
      session.listening.isFetching.listen((_) => changed()),
      session.player.offer.listen(_onOffer),
    ];
  }

  final App app;
  final Session session;
  Page page;
  late final List<Action> _stops;
  Timer? _ticker;
  late final _sign = _SongSign(session);

  /// For the sign on a page with nobody in the corner.
  web.HTMLElement? _corner;
  web.HTMLElement? _black;
  web.HTMLElement? _saved;
  NowPlaying? _playing;
  int? _opening;

  /// The request that the last song came with.
  int? _asked;
  bool _selected = false;
  bool _isWarned = false;

  /// Whether it has the keys. What is opened from it is in front of it.
  bool get selected => _selected && app.current == page;
  bool isOver(Page page) => _selected && page == this.page;

  /// Somebody is on the sign or the page of a song, or will be as soon as that has come.
  bool get isBusy => _selected || _opening != null;
  Duration get now => app.platform.clock.steady;
  late final rest = MusicRest(now);
  BaseItemDto? get song => session.listening.song.value;
  bool get _isAtVideo => page.isA('watch');
  bool get visible => song != null && !_isAtVideo;
  bool get _hasSign => visible || session.listening.isFetching.value && !_isAtVideo;

  /// A video that was on has to be out of the way first: SessionHost in the client.
  void _onStart() {
    if (app._stage != null) bringUp();
  }

  /// What begins by itself is in front of whatever somebody has open.
  void bringUp() {
    app.saver.touch();
    wake();
    app._clearStage();
    if (_playing != null) return app._uncoverAll(page);
    if (page != app.current) attach(app.current!);
    open();
  }

  /// A list can go on with a video, which has a page of its own. Whoever asks for one brings the page for it.
  void _onSong() {
    final player = session.player;
    final isSameList = _asked == player.asked.value;
    if (song != null) _asked = player.asked.value;
    if (song != null || !isSameList || !player.hasVideo) return changed();
    app._bringUp(session);
    changed();
  }

  /// A book goes on from any page, and its own may never have been open. A video says this itself.
  void _onPlayback(PlaybackNotice notice) {
    if (notice == PlaybackNotice.watchedElsewhere && !session.player.hasVideo) {
      app.toasts.show(t('player_notice_elsewhere'), subject: 'player');
    }
  }

  /// The page of the song asks about the sleep timer itself. Anywhere else it is only said, once.
  void _onOffer(Offer? offer) {
    final isWarning = offer is SleepOffer;
    if (isWarning && !_isWarned && visible && (_playing == null || !selected)) {
      app.toasts.show(
        describeSleepLeft(offer.secondsLeft),
        title: t('sleep_timer'),
        icon: 'sleep',
        subject: 'sleep',
        time: 'offerTimeout',
      );
    }
    _isWarned = isWarning;
  }

  void attach(Page next) {
    // What was being loaded has come, below the page of what plays.
    final isInFront = _playing != null && page.isOnWay;
    _opening = null;
    _playing?.dispose();
    _corner?.remove();
    _black?.remove();
    page = next;
    _saved = null;
    _selected = false;
    _playing = null;
    _corner = _black = null;
    changed();
    if (isInFront) open();
  }

  /// The sign stands before whoever is here, once [page] has them in its corner.
  void settle(Page page) {
    if (page == this.page && _hasSign) _stand();
  }

  void _stand() {
    final corner =
        page.root.querySelector('.corner') ??
        page.ground.root.querySelector('.corner') ??
        (_corner ??= add(app.screen, 'corner'));
    if (_sign.root.parentElement != corner) corner.insertBefore(_sign.root, corner.firstChild);
  }

  void changed() {
    app.screen.classList.toggle('with-music', _hasSign);
    // The places above the page have the rest of their line.
    page.bar?._reveal();
    _hasSign ? _stand() : _sign.root.remove();
    _sign.update(song);
    if (!visible) {
      _ticker?.cancel();
      _ticker = null;
      dismiss();
      _black?.remove();
      _black = null;
      return;
    }
    _ticker ??= Timer.periodic(const Duration(milliseconds: 500), (_) {
      unawaited(session.player.tick());
      update();
    });
    update();
  }

  void update() {
    final item = song;
    if (item == null || !visible) return;
    _sign.update(item);
    if (app.saver.idle.isHeldBack) rest.touch(now);
    rest.tick(now);
    if (rest.place case final place?) {
      final black = _black ??= add(app.screen, 'black');
      final label = session.player.hasFailed ? _explainMusic(session) : '${item.name}    ·    ${item.artistLine}';
      final lyrics = session.listening.lyrics.value;
      final sung = lyrics?.indexAt(session.playback.position.value) ?? -1;
      final line = sung < 0 ? null : lyrics!.verses[sung].text;
      if (black.firstElementChild?.className == 'moving place-$place' && black.textContent == '$label${line ?? ''}')
        return;
      black.textContent = '';
      final small = add(black, 'moving place-$place');
      add(small, 'caption', label);
      if (line != null) add(small, 'note', line);
    } else {
      _playing?.update();
    }
  }

  bool wake() {
    if (!rest.touch(now)) return false;
    _black?.remove();
    _black = null;
    update();
    return true;
  }

  void remember(web.HTMLElement? element) => _saved = element;

  void select() {
    if (!visible) return;
    _saved = page.focus;
    _selected = true;
    page.highlight(_sign.root);
  }

  /// Returns whether it plays.
  Future<bool> playWhole(BaseItemDto item) async {
    final start = session.listening.play(item);
    await _openAfter(start);
    return start;
  }

  Future<void> playMix(BaseItemDto item) => _openAfter(session.listening.playMix(item));

  Future<void> shuffle(BaseItemDto item) => _openAfter(session.listening.play(item, isShuffled: true));

  Future<void> playMixed(MusicQuery query) => _openAfter(session.listening.playShuffled(query));

  /// One of a long list, which lets go of songs far from the highlight. The rest of the list follows.
  Future<void> playFrom(PagedList<BaseItemDto> songs, int index) async {
    if (songs[index] == null) {
      session.player.ask();
      if (!await _waitFor(songs.retry(index))) return;
    }
    final start = session.listening.playFrom(songs, index);
    if (songs[index] != null) open();
    await start;
  }

  Future<void> _openAfter(Future<bool> start) async {
    if (await _waitFor(start) && await start) open();
  }

  /// Returns whether somebody still waits for it as well.
  Future<bool> _waitFor(Future<void> work) async {
    final request = _opening = session.player.asked.value;
    await work;
    if (_opening != request) return false;
    _opening = null;
    return session.player.asked.value == request && page.active;
  }

  static String? _describeAdded(MusicNotice notice) => switch (notice) {
    MusicNotice.queued => t('notice_queued'),
    MusicNotice.playsNext => t('notice_plays_next'),
    _ => null,
  };

  void _tell(MusicNotice notice) {
    if (_describeAdded(notice) case final added?) {
      app.toasts.show(added);
      return;
    }
    final words = switch (notice) {
      MusicNotice.nothingToPlay => t('nothing_to_play'),
      MusicNotice.failed => t('error_unexpected'),
      _ => null,
    };
    if (words == null) return;
    _opening = null;
    app._news.add(words);
    page.goOn();
    app._showNews();
  }

  void open() {
    _opening = null;
    if (!visible || _playing != null) return;
    if (!_selected) _saved = page.focus;
    _selected = true;
    _playing = NowPlaying(this);
    update();
  }

  void dismiss() {
    if (!_selected) return;
    _opening = null;
    _playing?.dispose();
    _playing = null;
    _selected = false;
    page.relight(_saved);
    _saved = null;
    page.goOn();
  }

  bool press(Key key, {required bool repeat}) {
    if (!selected) return false;
    if (_playing case final playing?) {
      playing.press(key, repeat);
    } else if (key == Key.ok) {
      open();
    } else if (key == Key.right) {
      if (!page.corner.isThere) return true;
      dismiss();
      page.corner.enter();
    } else if (key != Key.up) {
      dismiss();
    }
    return true;
  }

  void control(ControlRequest request) {
    if (!visible) return;
    final player = session.player;
    switch (request) {
      case ControlPress(button: ControlButton.stop):
        unawaited(session.stop());
      case ControlPress(button: ControlButton.pause):
        player.pause();
      case ControlPress(button: ControlButton.play):
        player.unpause();
      case ControlPress(button: ControlButton.playPause):
        if (player.hasFailed) {
          player.retry();
        } else {
          player.togglePause();
        }
      case ControlPress(button: ControlButton.next):
        player.next();
      case ControlPress(button: ControlButton.previous):
        player.previous();
      case ControlPress(button: ControlButton.shuffle):
        player.queue.toggleShuffle();
      case ControlSkip(:final by):
        player.seekBy(session.step(by));
      default:
        break;
    }
    update();
  }

  void hide() {
    _playing?.mark.cancel();
    if (visible) session.suspend();
  }

  /// Time out of sight is not time that somebody sat there without touching anything.
  void resume() {
    wake();
    if (visible) unawaited(session.resume());
  }

  void dispose() {
    for (final stop in _stops) {
      stop();
    }
    app.screen.classList.remove('with-music');
    _ticker?.cancel();
    _sign.root.remove();
    _corner?.remove();
    _black?.remove();
    _playing?.dispose();
  }
}
