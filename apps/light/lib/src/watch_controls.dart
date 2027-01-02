part of 'pages.dart';

enum _Menu { live, audio, subtitles, chapters, previous, next, heart, more }

/// What stands over a film, and has the keys while somebody chooses something there.
abstract interface class _WatchBar {
  bool get visible;

  /// Whether the remote is on the buttons below the line.
  bool get inMenu;
  _PlayingOptions get panel;
  void show();
  void hide();

  /// Says what is on its way, until there is something to control.
  void introduce(BaseItemDto item);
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
  PlaybackNotice.watchedElsewhere => t('player_notice_elsewhere'),
  _ => null,
};

/// Says that nothing comes from a channel while it is asked again, and no longer: "this channel" would be the next one. Returns
/// what ends that.
Action _tellSilence(App app, Playback playback) {
  const subject = 'silence';
  String? channel;
  final heard = playback.notices.listen((notice) {
    if (notice != PlaybackNotice.channelSilent) return;
    channel = playback.state.value.item?.id;
    app.toasts.show(t('player_notice_channel_silent'), subject: subject);
  });
  final seen = playback.state.listen((state) {
    if (state.phase != PlaybackPhase.loading || state.item?.id != channel) app.toasts.remove(subject);
  });
  return () {
    unawaited(heard.cancel());
    seen();
    app.toasts.remove(subject);
  };
}

class _Controls implements _WatchBar {
  _Controls(this.page, this.session, this.mark) {
    bar = add(page.root, 'transport')..concealed = true;
    final line = add(bar, 'watch-title');
    final names = add(line, 'watch-names');
    title = add(names, 'watch-name type-title');
    detail = add(names, 'type-body');
    _stopTime = _showTime(page, session, add(line, 'time-left type-label'), when: _isNearEnd);
    end = add(line, 'ending type-label');
    final row = add(bar, 'readout type-label');
    play = add(row, 'state');
    place = add(row, 'place');
    final rail = add(row, 'rail');
    ground = add(rail, 'ground');
    recorded = add(ground, 'recorded');
    sought = add(ground, 'sought');
    fill = add(ground, 'elapsed');
    marker = add(rail, 'marker');
    preview = _Preview(marker, session);
    length = add(row, 'length');
    note = add(bar, 'watch-note type-small');
    buttons = add(bar, 'options');
  }

  final Page page;
  final Session session;
  final Scrubber mark;
  late final Action _stopTime;
  Playback get playback => session.playback;
  late final web.HTMLElement bar,
      title,
      detail,
      end,
      ground,
      recorded,
      sought,
      fill,
      marker,
      play,
      place,
      length,
      note,
      buttons;
  late final _Preview preview;
  final _buttons = <_Menu, web.HTMLElement>{};
  @override
  late final panel = _PlayingOptions(page, session, page.root, _returnToBar);
  _Menu? _menu;

  /// Where somebody was last while the bar was there.
  _Menu? _last;
  bool _saving = false;
  (List<Chapter>, Duration)? _cutFor;
  @override
  bool get visible => !bar.concealed;
  @override
  bool get inMenu => _menu != null;

  @override
  void introduce(BaseItemDto item) {
    _name(item);
    bar.classList.add('coming');
    show();
  }

  void _name(BaseItemDto item) {
    final caption = captionAnywhere(item);
    _write(title, caption.title);
    _write(detail, item.episodeCode == null ? '' : caption.detail ?? item.episodeCode!);
  }

  @override
  void update(PlaybackState state) {
    final item = state.item;
    if (item != null) _name(item);
    bar.classList.remove('coming');
    play.className = state.phase == PlaybackPhase.paused ? 'state paused glyph pause' : 'state glyph play';
    preview.update(item, state.source);
    _cut(session.player.chapters.value);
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
    _last = null;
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
    final span = TimelineSpan.of(playback, now: session.liveTv.now());
    final fraction = span.shareOf(at);
    final seen = span.shareOf(playback.position.value);
    recorded.style.transform = 'scaleX(${playback.isComingIn ? span.shareOf(playback.reach.value) : 1})';
    fill.style.transform = 'scaleX(${min(fraction, seen)})';
    sought.style.transform = 'scaleX(${max(fraction, seen)})';
    marker.style.transform = 'translateX(${fraction * 100}%)';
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
    _write(note, playback.subtitlesWaited >= subtitlePatience ? t('player_subtitles_wait') : '');
  }

  /// The line has a gap where a chapter begins.
  void _cut(List<Chapter> chapters) {
    final length = mark.length;
    if (_cutFor == (chapters, length)) return;
    _cutFor = (chapters, length);
    final places = [
      if (length > Duration.zero)
        for (final Chapter(:start) in chapters)
          if (start > Duration.zero) 100 * start.inMilliseconds / length.inMilliseconds,
    ];
    final parts = [
      for (final place in places)
        'var(--black) calc($place% - var(--lineCut) / 2), var(--clear) 0, '
            'var(--clear) calc($place% + var(--lineCut) / 2), var(--black) 0',
    ];
    ground.style.setProperty(
      '-webkit-mask-image',
      parts.isEmpty ? '' : 'linear-gradient(90deg, ${parts.join(', ')}, var(--black) 100%)',
    );
  }

  @override
  void notice(PlaybackNotice event) {
    if (_describeNotice(event) case final text?) page.app.toasts.show(text, subject: 'player');
  }

  @override
  void openMenu() => _select(_buttons.containsKey(_last) ? _last! : _buttons.keys.first);

  void _select(_Menu menu) {
    page.root.classList.add('buttons-focused');
    _last = _menu = menu;
    page.select(_buttons[menu]);
  }

  void _returnToBar() {
    page.root.classList.remove('has-list');
    if (_menu case final menu?) _select(menu);
  }

  @override
  void closeMenu() {
    if (!inMenu && !panel.open) return;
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
      if (page.active) page.app.toasts.show(t('error_unexpected'));
    } finally {
      _saving = false;
    }
  }

  @override
  void press(Key key, {required bool repeat}) {
    if (panel.open) {
      panel.press(key);
      if (!panel.open) _returnToBar();
      return;
    }
    final menu = _menu!;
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
