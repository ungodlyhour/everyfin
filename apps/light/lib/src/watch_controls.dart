part of 'pages.dart';

enum _Menu { audio, subtitles, shape, information }

typedef _Choice = ({String name, bool on, Action choose});

class _Controls {
  _Controls(this.page, this.session, this.mark) {
    bar = add(page.root, 'transport')..concealed = true;
    final line = add(bar, 'watch-title');
    title = add(line, 'name');
    end = add(line, 'ending');
    final rail = add(bar, 'rail');
    fill = add(rail, 'elapsed');
    marker = add(rail, 'marker');
    preview = _Preview(marker, session);
    final row = add(bar, 'readout');
    play = add(row, 'state');
    place = add(row, 'place');
    length = add(row, 'length');
    note = add(row, 'watch-note');
    buttons = add(row, 'options');
    drawer = add(page.root, 'drawer')..concealed = true;
  }

  final Page page;
  final Session session;
  final Scrubber mark;
  Playback get playback => session.playback;
  late final web.HTMLElement bar, title, end, fill, marker, play, place, length, note, buttons, drawer;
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
    title.textContent = [?item?.seriesName, ?item?.episodeCode, ?item?.name].join('   ·   ');
    play.className = state.phase == PlaybackPhase.paused ? 'state paused' : 'state';
    play.title = state.phase == PlaybackPhase.paused ? t('play') : t('pause');
    length.textContent = state.duration > Duration.zero ? '/   ${timeOf(state.duration)}' : '';
    preview.update(item, state.source);
    final available = [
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
          _Menu.audio => t('audio'),
          _Menu.subtitles => t('subtitles'),
          _Menu.shape => t('picture_size'),
          _Menu.information => t('playback_info'),
        };
        _buttons[option] = add(buttons, 'button ${option.name}', name);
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
    final fraction = duration > Duration.zero ? (at.inMilliseconds / duration.inMilliseconds).clamp(0, 1) : 0;
    final amount = '${fraction * 100}%';
    fill.style.width = marker.style.left = amount;
    _write(place, timeOf(at));
    if (target == null) {
      preview.hide();
    } else {
      preview.show(target, fraction.toDouble(), mark);
    }
    if (duration > Duration.zero) {
      final finish = session.platform.clock.now().add(duration - at);
      String two(int n) => n.toString().padLeft(2, '0');
      _write(end, t('ends_at', {'time': '${two(finish.hour)}:${two(finish.minute)}'}));
    } else {
      _write(end, '');
    }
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
    _notice = Timer(const Duration(seconds: 4), () {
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
      if (menu == _Menu.information) {
        final setting = session.preferences.isInfoShown;
        setting.value = !setting.value;
        return closeMenu();
      }
      _choices = _options(menu);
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
    (_lines[index].parentElement as web.HTMLElement).style.transform = 'translateY(-${first * 86}px)';
    page.select(_lines[index]);
  }

  List<_Choice> _options(_Menu menu) {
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
          name: [
            name.called.isEmpty ? tracks.firstWhere((s) => s.index == index).displayTitle ?? '$index' : name.called,
            ?name.layout,
            if (name.isForced) t('track_forced'),
            if (name.isForHardOfHearing) t('track_hard_of_hearing'),
            if (name.number != null) '${name.number}',
          ].join('   ·   '),
          on: current == index,
          choose: () => audio ? player.selectAudio(index) : player.selectSubtitle(index),
        ),
      if (!audio && playback.canDrawInSubtitles && session.profile.policy?.enableVideoPlaybackTranscoding != false)
        (name: t('draw_in_subtitles'), on: false, choose: playback.drawInSubtitles),
    ];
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
