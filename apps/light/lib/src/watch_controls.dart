part of 'pages.dart';

enum _Menu { live, audio, subtitles, chapters, previous, next, heart, more }

/// What stands over a film, and has the keys while somebody chooses something there.
abstract interface class _WatchBar {
  bool get visible;
  bool get inMenu;
  void show();
  void hide();
  void update(PlaybackState state);
  void time();
  void tick();
  void notice(PlaybackNotice event);
  void openMenu();
  void closeMenu();
  void press(Key key, {required bool repeat});
  void dispose();
}

String? _describeNotice(PlaybackNotice event) => switch (event) {
  PlaybackNotice.subtitlesFailed => t('player_notice_subtitles'),
  PlaybackNotice.startMissed => t('player_notice_start'),
  PlaybackNotice.pressMissing => t('player_notice_press'),
  PlaybackNotice.qualityLowered => t('player_notice_quality'),
  PlaybackNotice.deliveryChanged => t('player_notice_delivery'),
  _ => null,
};

class _Controls implements _WatchBar {
  _Controls(this.page, this.session, this.mark) {
    bar = add(page.root, 'transport')..concealed = true;
    final line = add(bar, 'watch-title');
    title = add(line, 'name type-title');
    _stopTime = _showTime(page, session, add(line, 'time-left type-label'), when: _isNearEnd);
    end = add(line, 'ending type-label');
    final row = add(bar, 'readout type-label');
    play = add(row, 'state');
    place = add(row, 'place');
    final rail = add(row, 'rail');
    recorded = add(rail, 'recorded');
    fill = add(rail, 'elapsed');
    marker = add(rail, 'marker');
    preview = _Preview(marker, session);
    length = add(row, 'length');
    note = add(bar, 'watch-note');
    buttons = add(bar, 'options');
  }

  final Page page;
  final Session session;
  final Scrubber mark;
  late final Action _stopTime;
  Playback get playback => session.playback;
  late final web.HTMLElement bar, title, end, recorded, fill, marker, play, place, length, note, buttons;
  late final _Preview preview;
  final _buttons = <_Menu, web.HTMLElement>{};
  late final panel = _PlayingOptions(page, session, page.root, _returnToBar);
  _Menu? _menu;
  bool _saving = false;
  Timer? _notice;
  @override
  bool get visible => !bar.concealed;
  @override
  bool get inMenu => _menu != null;

  @override
  void update(PlaybackState state) {
    final item = state.item;
    if (item != null) {
      final caption = captionAnywhere(item);
      title.textContent = [
        caption.title,
        if (item.episodeCode != null) caption.detail ?? item.episodeCode,
      ].join('  ·  ');
    }
    play.className = state.phase == PlaybackPhase.paused ? 'state paused glyph play' : 'state glyph pause';
    play.title = state.phase == PlaybackPhase.paused ? t('play') : t('pause');
    preview.update(item, state.source);
    _offer(state);
    time();
  }

  bool get _canCatchUp => playback.isBehind && playback.canSeek;

  void _offer(PlaybackState state) {
    final item = state.item;
    final player = session.player;
    final queue = player.queue.state.value;
    final available = {
      if (_canCatchUp) _Menu.live: (t('go_to_live'), 'liveTv'),
      if (state.audioStreams.length > 1) _Menu.audio: (t('audio'), 'audio'),
      if (state.subtitleStreams.isNotEmpty) _Menu.subtitles: (t('subtitles'), 'subtitles'),
      if (player.chapters.value.length > 1) _Menu.chapters: (t('chapters'), 'chapters'),
      if (queue.before != null) _Menu.previous: (t('previous'), 'previous'),
      if (queue.after case final next?)
        _Menu.next: (next.item.type == BaseItemKind.episode ? t('next_episode') : t('next'), 'next'),
      if (item != null)
        _Menu.heart: (
          item.isFavorite ? t('favorite_remove') : t('favorite_add'),
          item.isFavorite ? 'favorite' : 'favoriteBorder',
        ),
      _Menu.more: (t('more'), 'more'),
    };
    if (_buttons.length != available.length || !available.keys.every(_buttons.containsKey)) {
      closeMenu();
      buttons.textContent = '';
      _buttons.clear();
    }
    for (final option in available.keys) {
      final (label, glyph) = available[option]!;
      final button = _buttons[option] ??= add(buttons, 'button');
      if (button.title == label) continue;
      button.title = label;
      button.className = 'button $glyph';
      button.textContent = '';
      add(button, 'glyph $glyph');
      if (option != _Menu.heart) add(button, 'word', label);
      if (_menu == option && !panel.open) button.classList.add('selected');
    }
  }

  @override
  void show() {
    if (visible) return;
    bar.concealed = false;
    page.root.classList.add('has-bar');
    time();
    tick();
  }

  @override
  void hide() {
    closeMenu();
    bar.concealed = true;
    page.root.classList.remove('has-bar');
    preview.clear();
  }

  @override
  void time() {
    if (!visible) return;
    // Nothing moves under someone who is choosing.
    if (!inMenu && _buttons.isNotEmpty && _buttons.containsKey(_Menu.live) != _canCatchUp) _offer(playback.state.value);
    final target = mark.target.value;
    final at = target ?? playback.position.value;
    final duration = mark.length;
    final fraction = _recordedShare(at);
    final amount = '${fraction * 100}%';
    fill.style.transform = 'scaleX($fraction)';
    marker.style.transform = 'translateX($amount)';
    _write(place, formatClock(at));
    if (target == null) {
      preview.hide();
    } else {
      preview.show(target, fraction.toDouble(), mark);
    }
    final now = session.platform.clock.now();
    final remaining = duration - at;
    _write(
      length,
      playback.isComingIn && (target == null ? playback.isAtLive : mark.isAtLive)
          ? t('live')
          : duration > Duration.zero
          ? '-${formatClock(remaining)}'
          : '',
    );
    _write(
      end,
      [
        formatTime(now),
        if (!playback.isComingIn && duration > Duration.zero) t('ends_at', {'time': formatTime(now.add(remaining))}),
      ].join('   '),
    );
  }

  @override
  void tick() {
    if (!visible) return;
    if (playback.isPaused.value) time();
    if (_notice == null) _write(note, playback.subtitlesWaited >= subtitlePatience ? t('player_subtitles_wait') : '');
  }

  @override
  void notice(PlaybackNotice event) {
    if (_describeNotice(event) case final text?) _say(text);
  }

  void _say(String text) {
    note.textContent = text;
    _notice?.cancel();
    _notice = Timer(delay('noticeDuration'), () {
      _notice = null;
      note.textContent = '';
    });
  }

  @override
  void openMenu() => _select(_buttons.keys.first);

  void _select(_Menu menu) {
    page.root.classList.add('buttons-focused');
    _menu = menu;
    page.select(_buttons[menu]);
  }

  void _returnToBar() {
    page.root.classList.remove('has-list');
    if (_menu case final menu?) _select(menu);
  }

  @override
  void closeMenu() {
    if (!inMenu) return;
    panel.clear();
    page.root.classList.remove('has-list');
    page.root.classList.remove('buttons-focused');
    _menu = null;
    page.select(null);
  }

  Future<void> _favorite(BaseItemDto item) async {
    if (_saving) return;
    _saving = true;
    try {
      final data = await session.library.setFavorite(item.id!, isFavorite: !item.isFavorite);
      final current = playback.state.value.item;
      if (page.active && current?.id == item.id && current != null) {
        playback.updateItem(BaseItemDto({...current.json, 'UserData': data.json}));
      }
    } on Exception {
      if (page.active) _say(t('error_unexpected'));
    } finally {
      _saving = false;
    }
  }

  @override
  void press(Key key, {required bool repeat}) {
    final menu = _menu!;
    if (panel.open) {
      panel.press(key);
      if (!panel.open && key == Key.ok) closeMenu();
      return;
    }
    if (key == Key.up || key == Key.back) return closeMenu();
    if (key == Key.left || key == Key.right) {
      final menus = _buttons.keys.toList();
      final index = menus.indexOf(menu) + (key == Key.right ? 1 : -1);
      if (index >= 0 && index < menus.length) _select(menus[index]);
    } else if (key == Key.ok) {
      switch (menu) {
        case _Menu.live:
          closeMenu();
          unawaited(session.player.catchUp());
        case _Menu.audio:
          panel.showTracks(session, MediaStreamType.audio);
        case _Menu.subtitles:
          panel.showTracks(session, MediaStreamType.subtitle);
        case _Menu.chapters:
          panel.chapters();
        case _Menu.previous:
          unawaited(session.player.previous());
        case _Menu.next:
          unawaited(session.player.next());
        case _Menu.heart:
          if (playback.state.value.item case final item?) unawaited(_favorite(item));
        case _Menu.more:
          panel.more();
      }
      if (panel.open) page.root.classList.add('has-list');
    }
  }

  @override
  void dispose() {
    closeMenu();
    _stopTime();
    _notice?.cancel();
    preview.clear();
  }
}

void _write(web.Element element, String value) {
  if (element.textContent != value) element.textContent = value;
}

extension on web.HTMLElement {
  bool get concealed => hasAttribute('hidden');
  set concealed(bool value) => hidden = value.toJS;
}

List<_Choice> _pictureShapes(Session session) => [
  for (final shape in session.platform.playing.capabilities.pictureShapes)
    (
      name: switch (shape) {
        PictureShape.fit => t('picture_fit'),
        PictureShape.stretch => t('picture_stretch'),
        PictureShape.zoom => t('picture_zoom'),
      },
      on: session.platform.device.pictureShape.value == shape,
      choose: () => session.player.setPictureShape(shape),
    ),
];

extension on _Options {
  /// Audio or subtitles of what plays. Those that this person understands come first, as on the page of a title.
  void showTracks(Session session, MediaStreamType type, {Action? onBack}) {
    final QueuePlayer(:playback) = session.player;
    final state = playback.state.value;
    final isAudio = type == MediaStreamType.audio;
    final tracks = isAudio ? state.audioStreams : state.subtitleStreams;
    final current = isAudio ? state.audioIndex : state.subtitleIndex;
    void select(int? index) =>
        unawaited(isAudio ? session.player.selectAudio(index!) : session.player.selectSubtitle(index));

    final canDrawIn =
        !isAudio && playback.canDrawInSubtitles && session.profile.policy?.enableVideoPlaybackTranscoding != false;
    final lines = [
      if (!isAudio) (name: t('off'), detail: null, on: current == null, choose: () => select(null)),
      for (final (:index, :label, :detail) in listTracks(
        tracks,
        languages: trackLanguages(session.profile, session.preferences, tracks, selected: current),
        isConverted: playback.isConverted,
      ))
        (name: label, detail: detail, on: current == index, choose: () => select(index)),
      if (canDrawIn)
        (
          name: t('draw_in_subtitles'),
          detail: t('draw_in_subtitles_detail'),
          on: false,
          choose: () => unawaited(playback.drawInSubtitles()),
        ),
    ];
    show(
      isAudio ? t('audio') : t('subtitles'),
      [for (final (:name, detail: _, :on, :choose) in lines) (name: name, on: on, choose: choose)],
      detail: (index) => lines[index].detail,
      onBack: onBack,
    );
  }
}
