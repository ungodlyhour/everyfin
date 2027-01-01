part of 'pages.dart';

enum _SongButton { lyrics, chapters, queue, shuffle, previous, playPause, next, repeat, speed, heart, more }

enum _SongFocus { buttons, timeline, offer, side }

/// The listening page covers the current page. Back uncovers it in place.
class NowPlaying {
  NowPlaying(this.strip) {
    glow = add(root, 'glow', null, 'img') as web.HTMLImageElement;
    clock = add(timeline, 'song-time');
    final rail = add(timeline, 'rail');
    fill = add(rail, 'elapsed');
    knob = add(rail, 'marker');
    left = add(timeline, 'song-left');
    final buttons = add(root, 'controls');
    for (final action in _SongButton.values) {
      controls[action] = add(buttons, 'button ${action.name}');
    }
    stops = [
      player.queue.state.listen((_) => update()),
      player.chapters.listen((_) => update()),
      mark.target.listen((_) => time()),
      session.preferences.isShowingLyrics.listen((_) => update()),
      session.playback.notices.listen((notice) {
        if (notice == PlaybackNotice.speedRefused) strip.app.toasts.show(t('player_notice_speed'), subject: 'player');
      }).cancel,
      player.offer.listen(_hear),
    ];
    page.highlight(controls[button]);
    // The card of the sleep timer is in front of these.
    root
      ..append(cover)
      ..append(info)
      ..append(side);
    _hear(player.offer.value);
  }

  final MusicStrip strip;
  Page get page => strip.page;
  Session get session => strip.session;
  QueuePlayer get player => session.player;
  late final root = add(strip.app.screen, 'listening');
  late final cover = add(root, 'cover');
  late final info = add(root, 'record');
  late final name = add(info, 'heading type-display');
  late final artist = add(info, 'type-title');
  late final album = add(info, 'type-heading');
  late final sound = add(info, 'type-small');
  late final side = add(root, 'song-side');
  late final timeline = add(root, 'song-timeline type-label');
  late final web.HTMLElement clock, fill, knob, left;
  late final web.HTMLImageElement glow;
  late final List<Action> stops;
  late final mark = Scrubber(player: player, profile: session.profile, steady: () => strip.now);
  late final _offers = _Offers(page, session, onAge: () {}, over: root, light: page.highlight);
  late final panel = _PlayingOptions(page, session, root, update);
  final controls = <_SongButton, web.HTMLElement>{};
  final rows = Window<web.HTMLElement>();
  final lines = Window<_SongLine>();
  _SongButton button = _SongButton.playPause;
  _SongFocus focus = _SongFocus.buttons;
  String? songId;
  bool queue = false;
  int at = 0;
  int? reading;
  Duration? follow;

  /// What is moved in the queue, and where it was.
  ({String id, int from})? lifted;
  Timer? _hold;
  (Lyrics?, int?, int, int)? _shown;
  (QueueState, int, Object?)? _queueShown;

  /// Nobody sings in a book, or wants its files in another order. It has chapters, and can be read faster.
  List<_SongButton> get _offered {
    final isSong = strip.song!.isSong;
    final hasChapters = !isSong && player.chapters.value.length > 1;
    final hasSpeeds = !isSong && session.platform.playing.capabilities.speeds.length > 1 && player.canSetSpeed;
    return [
      for (final button in _SongButton.values)
        if (switch (button) {
          _SongButton.lyrics || _SongButton.shuffle || _SongButton.repeat => isSong,
          _SongButton.chapters => hasChapters,
          _SongButton.speed => hasSpeeds,
          _ => true,
        })
          button,
    ];
  }

  Lyrics? get lyrics => !queue && session.preferences.isShowingLyrics.value ? session.listening.lyrics.value : null;

  void dispose() {
    _hold?.cancel();
    // What is in front of it goes with it.
    for (var over = strip.app.current!; over != page && root.contains(over.root); over = strip.app.current!) {
      over.back();
    }
    for (final stop in stops) {
      stop();
    }
    mark.cancel();
    _offers.dispose();
    root.remove();
  }

  /// Only the end of the sleep timer is about music. Whoever is half asleep has one key to press.
  void _hear(Offer? offer) {
    final wasShown = _offers.isShown;
    _offers
      ..hear(offer is SleepOffer ? offer : null)
      ..show(isWanted: true);
    if (!_offers.isShown && focus == _SongFocus.offer) focus = _SongFocus.buttons;
    if (_offers.isShown && !wasShown && strip.selected && !panel.open) focus = _SongFocus.offer;
    if (_offers.isShown != wasShown) update();
  }

  void update() {
    final song = strip.song;
    if (song == null) return;
    if (song.id != songId) {
      if (!queue && focus == _SongFocus.side) focus = _SongFocus.buttons;
      songId = song.id;
      panel.clear();
      mark.cancel();
      reading = null;
      cover.textContent = '';
      final side = pixels(size('playingCover'));
      _fillCover(cover, session, song.poster, 'album', width: side, height: side);
      name.textContent = song.name;
      artist.textContent = song.playedLine;
      album.textContent = song.albumLine;
      final art = song.poster;
      if (art == null) {
        glow.removeAttribute('src');
      } else {
        glow.src = art.uri(session.client, width: size('glowWidth'), blur: size('glowBlur')).toString();
      }
    }
    final paused = session.playback.state.value.phase == PlaybackPhase.paused || player.hasFailed;
    final state = player.queue.state.value;
    final speed = session.playback.state.value.speed;
    final offered = _offered;
    for (final MapEntry(key: action, value: control) in controls.entries) {
      control.concealed = !offered.contains(action);
    }
    if (!offered.contains(button)) button = _SongButton.playPause;
    final hasLyrics = session.listening.lyrics.value != null;
    final hasSide = queue || lyrics != null;
    root.classList.toggle('beside', hasSide);
    cover.classList.toggle('roomy', size(hasSide ? 'songSide' : 'playingCover') >= size('largePicture'));
    if (!hasSide && focus == _SongFocus.side) focus = _SongFocus.buttons;
    void icon(_SongButton action, String glyph, String label, {bool on = false, bool faint = false}) {
      final control = controls[action]!;
      if (control.getAttribute('data-label') != label) {
        control.setAttribute('data-label', label);
        control.textContent = '';
        add(control, 'glyph $glyph');
      }
      control.classList.toggle('on', on);
      control.classList.toggle('faint', faint);
    }

    icon(
      _SongButton.lyrics,
      'lyrics',
      hasLyrics ? t('lyrics') : t('lyrics_none'),
      on: lyrics != null,
      faint: !hasLyrics,
    );
    icon(_SongButton.chapters, 'chapters', t('chapters'));
    icon(_SongButton.queue, 'queue', t('queue'), on: queue);
    icon(_SongButton.shuffle, 'shuffle', state.isShuffled ? t('shuffle_on') : t('shuffle_off'), on: state.isShuffled);
    icon(_SongButton.previous, 'previous', song.isSong ? t('previous_song') : t('previous'));
    icon(_SongButton.playPause, paused ? 'play' : 'pause', paused ? t('play') : t('pause'));
    icon(_SongButton.next, 'next', song.isSong ? t('next_song') : t('next'), faint: state.after == null);
    icon(_SongButton.repeat, state.repeat == RepeatMode.repeatOne ? 'repeatOne' : 'repeat', switch (state.repeat) {
      RepeatMode.repeatAll => t('repeat_all'),
      RepeatMode.repeatOne => t('repeat_song'),
      _ => t('repeat_off'),
    }, on: state.repeat != RepeatMode.repeatNone);
    icon(_SongButton.speed, 'speed', [t('speed'), if (speed != 1) describeSpeed(speed)].join(_apart), on: speed != 1);
    icon(
      _SongButton.heart,
      song.isFavorite ? 'favorite' : 'favoriteBorder',
      song.isFavorite ? t('favorite_remove') : t('favorite_add'),
      on: song.isFavorite,
    );
    icon(_SongButton.more, 'more', t('more'));
    _write(sound, player.hasFailed ? _explainMusic(session) : playingSound(session.playback.state.value));
    time();
    if (queue) {
      _drawQueue(state);
    } else {
      _drawLyrics(lyrics);
    }
    if (panel.open) return;
    if (focus == _SongFocus.offer) return _offers.enter();
    _offers.leave();
    page.highlight(switch (focus) {
      _SongFocus.buttons => controls[button],
      _SongFocus.timeline || _SongFocus.offer => timeline,
      _SongFocus.side => queue ? lines[at].root : side,
    });
  }

  void time() {
    final position = mark.target.value ?? session.playback.position.value;
    final duration = mark.length;
    _write(clock, formatClock(position));
    _write(left, '-${formatClock(duration - position)}');
    final fraction = duration == Duration.zero ? 0 : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);
    fill.style.transform = 'scaleX($fraction)';
    knob.style.transform = 'translateX(${fraction * 100}%)';
  }

  void _drawQueue(QueueState state) {
    if (state.entries.isEmpty) {
      focus = _SongFocus.buttons;
      return;
    }
    if (focus != _SongFocus.side) {
      at = state.index;
    } else if (_queueShown case (final before, _, _) when before != state && lifted == null) {
      List<String> idsOf(QueueState state) => [for (final entry in state.entries) entry.id];
      at = followHighlight(at, from: idsOf(before), to: idsOf(state));
    }
    at = at.clamp(0, state.entries.length - 1);
    if (_queueShown == (state, at, lifted)) return;
    if (_queueShown?.$1 != state || _queueShown?.$3 != lifted) {
      _clearSide();
      _shown = null;
      final title = add(side, 'queue-title type-heading', t('queue'));
      add(title, 'queue-place type-small', describeQueue(state), 'span');
      add(add(side, 'song-queue'), 'queue-lines');
    }
    _queueShown = (state, at, lifted);
    final clip = side.lastElementChild as web.HTMLElement;
    final list = clip.firstElementChild as web.HTMLElement;
    final strip = Strip(count: state.entries.length, step: size('songRow'), extent: clip.clientHeight, focus: at);
    lines.show(strip.kept, (i) {
      final line = _SongLine(list, state.entries[i].item, i, hasArtist: true)..showPlaying(session);
      if (state.entries[i].id == lifted?.id) line.showMoving();
      return line..load(session);
    }, (line) => line.remove());
    list.style.transform = 'translateY(-${strip.offset}px)';
  }

  void _clearSide() {
    rows.clear((row) => row.remove());
    lines.clear((line) => line.remove());
    side.textContent = '';
  }

  void _drawLyrics(Lyrics? lyrics) {
    final position = session.playback.position.value;
    if (reading != null && lyrics?.isTimed == true && follow != null && strip.now >= follow!) {
      reading = null;
      focus = _SongFocus.buttons;
    }
    final sung = lyrics?.indexAt(position) ?? -1;
    final cut = sung < 0 ? 0 : lyrics!.verses[sung].sungAt(position);
    final state = (lyrics, reading, sung, cut);
    if (_shown == state && _queueShown == null) return;
    if (_shown?.$1 != lyrics || _queueShown != null) {
      _clearSide();
      _queueShown = null;
      if (lyrics != null) add(side, 'verses type-title');
    }
    _shown = state;
    if (lyrics == null) {
      reading = null;
      return;
    }
    final list = side.firstElementChild as web.HTMLElement;
    final middle = (reading ?? sung).clamp(0, lyrics.verses.length - 1);
    final reach = side.clientHeight ~/ size('verseSize') + 1;
    final first = (middle - reach).clamp(0, middle);
    final last = (middle + reach).clamp(middle, lyrics.verses.length - 1);
    // Keep just the verses around the eye line. Wrapped lines have different heights.
    rows.show(Iterable.generate(last - first + 1, (i) => first + i), (i) {
      final line = add(list, 'verse', lyrics.verses[i].text);
      line.style.order = '$i';
      return line;
    }, (e) => e.remove());
    for (var i = first; i <= last; i++) {
      final line = rows[i];
      final verse = lyrics.verses[i];
      line.classList.toggle('reading', reading == i);
      line.style.setProperty('--distance', '${(i - sung).abs()}');
      line.classList.toggle('timed', lyrics.isTimed && verse.start != null);
      line.classList.toggle('current', i == sung);
      line.classList.toggle('dim', (i - sung).abs() >= size('dimAfter'));
      if (i == sung) {
        line.textContent = '';
        add(line, 'sung', verse.text.substring(0, cut), 'span');
        add(line, 'rest', verse.text.substring(cut), 'span');
      } else if (line.firstElementChild != null) {
        line.textContent = verse.text;
      }
    }
    final line = rows[middle];
    final offset = lyrics.isTimed
        ? 'calc(var(--eyeLine) * ${side.clientHeight}px - ${line.offsetTop + line.offsetHeight / 2}px)'
        : '-${line.offsetTop.clamp(0, (list.scrollHeight - side.clientHeight).clamp(0, list.scrollHeight))}px';
    list.style.transform = 'translateY($offset)';
  }

  void _act() {
    final playQueue = player.queue;
    switch (button) {
      case _SongButton.lyrics:
        if (session.listening.lyrics.value == null) return;
        final pref = session.preferences.isShowingLyrics;
        pref.value = queue || !pref.value;
        queue = false;
      case _SongButton.chapters:
        panel.chapters();
      case _SongButton.speed:
        panel.speed();
      case _SongButton.queue:
        queue = !queue;
      case _SongButton.shuffle:
        playQueue.toggleShuffle();
      case _SongButton.previous:
        unawaited(player.previous());
      case _SongButton.playPause:
        strip.control(const ControlPress(ControlButton.playPause));
      case _SongButton.next:
        unawaited(player.next());
      case _SongButton.repeat:
        playQueue.setRepeat(playQueue.state.value.repeat.after);
      case _SongButton.heart:
        unawaited(session.listening.toggleFavorite());
      case _SongButton.more:
        openMenu();
    }
  }

  void _sideKey(Key key) {
    final state = player.queue.state.value;
    final words = lyrics;
    final count = queue ? state.entries.length : words!.verses.length;
    final here = queue ? at : reading!;
    if (key == Key.left || key == Key.down && here >= count - 1) {
      focus = _SongFocus.timeline;
      reading = null;
    } else if (key == Key.up || key == Key.down) {
      final next = (here + (key == Key.down ? 1 : -1)).clamp(0, count - 1);
      if (queue) {
        at = next;
      } else {
        reading = next;
        follow = strip.now + delay('lyricsReturnDelay');
      }
    } else if (queue) {
      final entry = state.entries[at];
      if (key != Key.ok) return;
      _hold = Timer(delay('holdDelay'), () => openEntry(entry));
    } else if (key == Key.ok && words!.isTimed) {
      final start = words.verses[here].start;
      if (start == null) return;
      unawaited(player.playFrom(start));
      reading = null;
      focus = _SongFocus.buttons;
    }
  }

  void channel(int direction) {
    if (lifted case final entry?) return carryFar(entry, direction);
    if (!panel.open) unawaited(direction > 0 ? player.next() : player.previous());
  }

  void release(Key key) {
    if (key == Key.ok && _hold?.isActive == true) {
      _hold!.cancel();
      return unawaited(player.goTo(player.queue.state.value.entries[at]));
    }
    if (key == Key.left || key == Key.right) mark.release(key == Key.right ? 1 : -1);
  }

  void press(Key key, bool repeat) {
    if (panel.open) return panel.press(key);
    _hold?.cancel();
    if (lifted case final entry?) {
      carry(entry, key);
      return update();
    }
    if (mark.target.value != null && (key == Key.ok || key == Key.back)) {
      key == Key.ok ? mark.confirm() : mark.cancel();
    } else if (key == Key.back) {
      return strip.dismiss();
    } else if (focus == _SongFocus.buttons) {
      if (key == Key.left || key == Key.right) {
        final buttons = _offered;
        button = buttons[(buttons.indexOf(button) + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1)];
      } else if (key == Key.up) {
        focus = _SongFocus.timeline;
      } else if (key == Key.ok) {
        _act();
      }
    } else if (focus == _SongFocus.side) {
      _sideKey(key);
    } else if (focus == _SongFocus.offer && _offers.press(key)) {
      return;
    } else if (key == Key.down) {
      focus = focus == _SongFocus.offer ? _SongFocus.timeline : _SongFocus.buttons;
    } else if (key == Key.up && focus == _SongFocus.timeline && _offers.isShown) {
      focus = _SongFocus.offer;
    } else if (key == Key.up) {
      if (queue) {
        focus = _SongFocus.side;
      } else if (lyrics case final words? when words.isTimed || side.scrollHeight > side.clientHeight) {
        focus = _SongFocus.side;
        reading = words.indexAt(session.playback.position.value).clamp(0, words.verses.length - 1);
        follow = strip.now + delay('lyricsReturnDelay');
      }
    } else if (key == Key.left || key == Key.right) {
      final direction = key == Key.right ? 1 : -1;
      repeat ? mark.repeat(direction) : mark.press(direction);
    } else if (key == Key.ok) {
      strip.control(const ControlPress(ControlButton.playPause));
    }
    if (strip._playing == this) update();
  }
}
