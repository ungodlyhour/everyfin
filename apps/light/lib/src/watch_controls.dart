part of 'pages.dart';

enum _Menu { live, audio, subtitles, shape, information }

typedef _Choice = ({String name, bool on, Action choose});

class _Controls {
  _Controls(this.page, this.session, this.mark) {
    bar = add(page.root, 'transport')..concealed = true;
    final line = add(bar, 'watch-title');
    title = add(line, 'name type-title');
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
    drawer = add(page.root, 'drawer')..concealed = true;
  }

  final Page page;
  final Session session;
  final Scrubber mark;
  Playback get playback => session.playback;
  late final web.HTMLElement bar, title, end, recorded, fill, marker, play, place, length, note, buttons, drawer;
  late final _Preview preview;
  final _buttons = <_Menu, web.HTMLElement>{};
  List<_Choice> _choices = [];
  List<web.HTMLElement> _lines = [];
  _Menu? _menu;
  int _at = 0;
  Timer? _notice;
  bool get visible => !bar.concealed;
  bool get inMenu => _menu != null;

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
    final available = [
      if (playback.isComingIn && playback.canSeek) _Menu.live,
      if (state.audioStreams.isNotEmpty) _Menu.audio,
      _Menu.subtitles,
      if (session.platform.playing.capabilities.pictureShapes.length > 1) _Menu.shape,
      _Menu.information,
    ];
    if (_buttons.length != available.length || !available.every(_buttons.containsKey)) {
      closeMenu();
      buttons.textContent = '';
      _buttons.clear();
      for (final option in available) {
        final name = switch (option) {
          _Menu.live => t('go_to_live'),
          _Menu.audio => t('audio'),
          _Menu.subtitles => t('subtitles'),
          _Menu.shape => t('picture_size'),
          _Menu.information => t('playback_info'),
        };
        final icon = switch (option) {
          _Menu.live => 'liveTv',
          _Menu.information => 'info',
          _Menu.shape => 'aspectRatio',
          _ => option.name,
        };
        _buttons[option] = add(buttons, 'button glyph $icon', name)..title = name;
      }
    }
    time();
  }

  void show() {
    if (visible) return;
    bar.concealed = false;
    page.root.classList.add('has-bar');
    time();
    tick();
  }

  void hide() {
    closeMenu();
    bar.concealed = true;
    page.root.classList.remove('has-bar');
    preview.clear();
  }

  void time() {
    if (!visible) return;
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

  void tick() {
    if (!visible) return;
    if (playback.isPaused.value) time();
    if (_notice == null) _write(note, playback.subtitlesWaited >= subtitlePatience ? t('player_subtitles_wait') : '');
  }

  void notice(PlaybackNotice event) {
    final text = switch (event) {
      PlaybackNotice.subtitlesFailed => t('player_notice_subtitles'),
      PlaybackNotice.startMissed => t('player_notice_start'),
      PlaybackNotice.pressMissing => t('player_notice_press'),
      PlaybackNotice.qualityLowered => t('player_notice_quality'),
      PlaybackNotice.deliveryChanged => t('player_notice_delivery'),
      _ => null,
    };
    if (text == null) return;
    note.textContent = text;
    _notice?.cancel();
    _notice = Timer(delay('noticeDuration'), () {
      _notice = null;
      note.textContent = '';
    });
  }

  void openMenu() => _select(_buttons.keys.first);

  void _select(_Menu menu) {
    _menu = menu;
    page.select(_buttons[menu]);
  }

  void _closeList() {
    drawer.concealed = true;
    drawer.textContent = '';
    page.root.classList.remove('has-list');
    _choices = [];
    _lines = [];
  }

  void closeMenu() {
    if (!inMenu) return;
    _closeList();
    _menu = null;
    page.select(null);
  }

  void press(Key key) {
    final menu = _menu!;
    if (_choices.isNotEmpty) {
      if (key == Key.back || key == Key.left) {
        _closeList();
        _select(menu);
      } else if (key == Key.ok) {
        final choice = _choices[_at];
        closeMenu();
        choice.choose();
      } else if (key == Key.up || key == Key.down) {
        _focus((_at + (key == Key.down ? 1 : -1)).clamp(0, _choices.length - 1));
      }
      return;
    }
    if (key == Key.up || key == Key.back) return closeMenu();
    if (key == Key.left || key == Key.right) {
      final menus = _buttons.keys.toList();
      final index = menus.indexOf(menu) + (key == Key.right ? 1 : -1);
      if (index >= 0 && index < menus.length) _select(menus[index]);
    } else if (key == Key.ok || key == Key.down) {
      if (menu == _Menu.live) {
        closeMenu();
        unawaited(session.player.catchUp());
        return;
      }
      if (menu == _Menu.information) {
        final setting = session.preferences.isInfoShown;
        setting.value = !setting.value;
        return closeMenu();
      }
      _choices = _trackChoices(session, menu);
      if (_choices.isEmpty) return;
      page.root.classList.add('has-list');
      drawer.concealed = false;
      add(drawer, 'name', _buttons[menu]!.textContent);
      final list = add(add(drawer, 'clip'), 'choices');
      _lines = [for (final choice in _choices) add(list, choice.on ? 'button chosen' : 'button', choice.name)];
      _focus(_choices.indexWhere((choice) => choice.on).clamp(0, _choices.length - 1));
    }
  }

  void _focus(int index) {
    _at = index;
    final first = (index - 4).clamp(0, _lines.length > 9 ? _lines.length - 9 : 0);
    (_lines[index].parentElement as web.HTMLElement).style.transform =
        'translateY(-${first * (size('navHeight') + size('lineInset'))}px)';
    page.select(_lines[index]);
  }

  void dispose() {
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

List<_Choice> _trackChoices(Session session, _Menu menu) {
  final playback = session.playback;
  final player = session.player;
  final state = playback.state.value;
  if (menu == _Menu.shape) {
    return [
      for (final shape in session.platform.playing.capabilities.pictureShapes)
        (
          name: switch (shape) {
            PictureShape.fit => t('picture_fit'),
            PictureShape.stretch => t('picture_stretch'),
            PictureShape.zoom => t('picture_zoom'),
          },
          on: session.platform.device.pictureShape.value == shape,
          choose: () => player.setPictureShape(shape),
        ),
    ];
  }
  final audio = menu == _Menu.audio;
  final tracks = audio ? state.audioStreams : state.subtitleStreams;
  final current = audio ? state.audioIndex : state.subtitleIndex;
  return [
    if (!audio) (name: t('off'), on: current == null, choose: () => player.selectSubtitle(null)),
    for (final MapEntry(key: index, value: name) in nameTracks(tracks).entries)
      (
        name: describeTrack(name),
        on: current == index,
        choose: () => audio ? player.selectAudio(index) : player.selectSubtitle(index),
      ),
    if (!audio && playback.canDrawInSubtitles && session.profile.policy?.enableVideoPlaybackTranscoding != false)
      (name: t('draw_in_subtitles'), on: false, choose: playback.drawInSubtitles),
  ];
}
