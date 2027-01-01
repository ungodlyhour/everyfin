part of 'pages.dart';

extension SongsOf on App {
  /// Every song of an artist, in the order of somebody's choice.
  void songsOf(Session session, BaseItemDto whole, Action back) =>
      _SongList(this, session, back, MusicQuery(MusicKind.songs, artistId: whole.id), whole: whole).open();
}

/// A song in a list: its cover or its [number], or a sign while it plays, its album and its length.
class _SongLine {
  _SongLine(
    web.Element parent,
    this.song,
    this.index, {
    bool hasArtist = false,
    bool hasAlbum = true,
    this.number,
    int? top,
  }) : root = add(parent, 'card song-line') {
    root.style.top = '${top ?? index * size('songRow')}px';
    _cover = add(root, 'cover');
    final words = add(root, 'song-words');
    final song = this.song;
    if (song == null) {
      add(words, 'song-wait');
      return;
    }
    add(words, 'type-label', song.name);
    if (hasArtist && song.artistLine.isNotEmpty) add(words, 'type-small', song.artistLine);
    if (hasAlbum) add(root, 'song-album type-small', song.album);
    final heart = add(root, 'song-heart');
    if (song.isFavorite) add(heart, 'glyph favorite');
    add(root, 'song-length type-small', song.runtime == null ? '' : formatClock(song.runtime!));
  }

  /// Null while it is still loading.
  final BaseItemDto? song;
  final int index;

  /// Instead of its cover.
  final int? number;
  final web.HTMLElement root;
  late final web.HTMLElement _cover;
  web.HTMLImageElement? _image;
  bool? _isPlaying;

  void showPlaying(Session session) {
    final isPlaying = song != null && song!.id == session.listening.song.value?.id;
    if (_isPlaying == isPlaying) return;
    _isPlaying = isPlaying;
    root.classList.toggle('playing', isPlaying);
    _drop();
    if (isPlaying) {
      add(_cover, 'glyph playing');
    } else if (number != null) {
      add(_cover, 'type-track', '$number');
    } else if (song != null && song!.poster == null) {
      add(_cover, 'glyph music');
    }
  }

  /// The sign that it is being moved takes the place of the heart.
  void showMoving() => add(root.querySelector('.song-heart')!..textContent = '', 'glyph move');

  void load(Session session) {
    if (_image != null || _isPlaying == true || number != null) return;
    final side = pixels(size('songPicture'));
    if (song?.poster case final art?) _image = picture(_cover, art, session, side, side);
  }

  void _drop() {
    _image?.removeAttribute('src');
    _image = null;
    _cover.textContent = '';
  }

  void remove() {
    _drop();
    root.remove();
  }
}

/// A few songs below each other, as one of the rows of a page.
class _SongRows extends _Line {
  _SongRows(super.session, super.parent, super.titles, super.top, super.extent) {
    for (final (i, song) in titles.items.indexed) {
      _songs.add(_SongLine(track, song, i)..showPlaying(session));
    }
  }

  final _songs = <_SongLine>[];

  @override
  web.HTMLElement at(int index) => _songs[index].root;

  @override
  void scroll(int focus) {}

  @override
  void load(int focus) => _loadAll();

  void _loadAll() {
    for (final song in _songs) {
      song.load(session);
    }
  }

  void showPlaying() {
    for (final song in _songs) {
      song.showPlaying(session);
    }
    _loadAll();
  }

  @override
  void remove() {
    for (final song in _songs) {
      song.remove();
    }
    root.remove();
  }
}

/// All songs of an artist on a page of their own, or those of a library under one of its tabs.
class _SongList with _Narrowing, _MusicOrder {
  _SongList(this.app, this.session, this.back, this._start, {this.whole, this.sections});

  final App app;
  final Session session;

  /// Whose songs these are.
  final BaseItemDto? whole;
  final _MusicSections? sections;
  final Action back;
  final MusicQuery _start;
  late final _kept = MusicListSettings(music: session.music, preferences: session.preferences, start: _start);

  @override
  late MusicQuery wish = _kept.restore();
  late PagedList<BaseItemDto> _songs;
  late int _revision;
  bool _isAbove = false;

  /// Which tool the highlight is on. Some of them come and go with the songs.
  String? _tool;
  int _index = 0;

  @override
  late Page page;
  @override
  late _Options menu;
  late web.HTMLElement _bar, _count, _area, _track, _note;
  final _tools = <({String id, web.HTMLElement button, Action run})>[];
  final _lines = Window<_SongLine>();
  final _strides = RowStrides();
  Timer? _rest;

  @override
  late final filters = session.music.filterOptions(_start);

  int get _total => _songs.total ?? 0;
  bool get _isOnSong => page.focus?.matches('.song-line') == true;

  @override
  void turnTo(MusicQuery next) {
    _kept.save(next, before: wish);
    wish = next;
    _index = 0;
    open();
  }

  void open() {
    _songs = session.music.list(wish);
    _revision = session.library.revision.value;
    show();
  }

  void show() {
    page = app.open(sections == null ? 'songs' : 'library songs tabbed', back);
    menu = _Options(page, 'library-options');
    if (whole case final whole?) {
      _corner(page, session);
      add(page.root, 'songs-name type-title', whole.name);
    }
    final bar = add(page.root, 'tools');
    _bar = add(bar, 'tool-buttons');
    _count = add(bar, 'count type-small');
    _area = add(page.root, 'song-lines');
    _track = add(_area, 'track');
    _note = add(_area, 'empty');
    _tools.clear();
    final stops = [
      _songs.revision.listen((_) => _draw()),
      session.listening.song.listen((_) => _draw()),
      session.library.revision.listen((_) => _renew()),
    ];
    page
      ..press = _press
      ..repeat = ((key) => sections?.above == true ? page.press(key) : _press(key, isRepeat: true))
      ..hold = (() => _songs[_index] == null ? null : app.itemMenu(session, _songs[_index]!, show, pageId: whole?.id))
      ..isBegun = (() => menu.open)
      ..onChannel = ((direction) => _isOnSong ? _go(_index - direction * _linesInSight) : null)
      ..control = (request) {
        if (request.isPlay && _isOnSong) _playFrom(_index);
      }
      ..leave = () {
        _rest?.cancel();
        for (final stop in stops) {
          stop();
        }
        _lines.clear((line) => line.remove());
      };
    sections?.attach(page, () {
      _isAbove = false;
      _draw();
    });
    _renew();
    _draw();
  }

  void _renew() {
    if (_revision != session.library.revision.value) {
      _revision = session.library.revision.value;
      // The server would mix them once more.
      if (wish.sort != MusicSort.random) _songs.refresh(firstOnly: true);
    }
    unawaited(_songs.visit(_index));
  }

  void _addTools() {
    final hasSongs = _total > 0;
    final tools = [
      if (hasSongs && session.profile.canPlayMedia) ...[
        (id: 'play', icon: 'play', label: t('play'), isOn: false, run: () => _playFrom(0)),
        (
          id: 'shuffle',
          icon: 'shuffle',
          label: t('shuffle'),
          isOn: false,
          run: () => unawaited(_strip.playMixed(wish)),
        ),
        if (whole case final whole? when choices.isEmpty)
          (id: 'mix', icon: 'mix', label: t('instant_mix'), isOn: false, run: () => unawaited(_strip.playMix(whole))),
      ],
      (id: 'sort', icon: order.icon, label: order.label, isOn: false, run: order.run),
      (id: 'filter', icon: 'filter', label: filterLabel(choices.count), isOn: !choices.isEmpty, run: filter),
    ];
    if (_tools.length == tools.length) return;
    _bar.textContent = '';
    _tools.clear();
    for (final (:id, :icon, :label, :isOn, :run) in tools) {
      final button = add(_bar, isOn ? 'button on' : 'button');
      add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
      _tools.add((id: id, button: button, run: run));
    }
  }

  int get _toolIndex => max(0, _tools.indexWhere((tool) => tool.id == _tool));

  int get _linesInSight => (heightOf('canvas') - _area.offsetTop) ~/ size('songRow') - 1;

  void _tell() {
    if (_total > 0) return _say(_note, '');
    if (_songs.failure case final failure?) return _sign(_note, failure);
    if (_songs.total == null) return _await(_note);
    choices.isEmpty ? _say(_note, t('library_empty')) : _offer(_note, t('list_no_match'), t('filter_reset'));
  }

  void _draw() {
    if (!page.root.isConnected) return;
    _addTools();
    if (_total > 0) _index = _index.clamp(0, _total - 1);
    if (_songs.total == 0 && choices.isEmpty) _isAbove = true;
    _count.textContent = _total == 0 ? '' : plural('song_count', _total);
    _tell();
    final strip = Strip.centred(
      count: _total,
      step: size('songRow'),
      extent: heightOf('canvas') - _area.offsetTop,
      focus: _index,
      margin: size('songsEnd'),
    );
    _track.style.transform = 'translateY(-${strip.offset}px)';
    _lines.drop((line) => !identical(line.song, _songs[line.index]), (line) => line.remove());
    _lines.show(strip.kept, (i) => _SongLine(_track, _songs[i], i, hasArtist: true), (line) => line.remove());
    for (final line in _lines.values) {
      line.showPlaying(session);
    }
    if (!menu.open && sections?.above != true) {
      page.select(_isAbove ? _tools[_toolIndex].button : (_total == 0 ? _lit(_note) : _lines[_index].root));
    }
    if (_rest?.isActive == true) return;
    for (final i in strip.kept) {
      _lines[i].load(session);
      if (_songs[i] == null) unawaited(_songs.ensure(i));
    }
  }

  void _press(Key key, {bool isRepeat = false}) {
    if (menu.open) {
      menu.press(key);
      if (page.active && !menu.open) _draw();
      if (!menu.open) page.whenBrowsing?.call();
      return;
    }
    if (key == Key.back) return back();
    _isAbove ? _pressAbove(key) : _pressSongs(key, isRepeat: isRepeat);
    if (!page.active) return;
    // Others can come before it with the songs.
    if (_isAbove) _tool = _tools[_toolIndex].id;
    _draw();
  }

  void _pressAbove(Key key) {
    switch (key) {
      case Key.up:
        sections == null ? page.upToMusic() : sections!.focus();
      case Key.down when _songs.total != 0 || !choices.isEmpty:
        _isAbove = false;
      case Key.left || Key.right:
        _tool = _tools[(_toolIndex + (key == Key.left ? -1 : 1)).clamp(0, _tools.length - 1)].id;
      case Key.ok:
        _tools[_toolIndex].run();
      default:
        break;
    }
  }

  void _pressSongs(Key key, {required bool isRepeat}) {
    switch (key) {
      case Key.ok when _total == 0:
        _songs.failure == null ? reset() : unawaited(_songs.retry(0));
      case Key.ok:
        _playFrom(_index);
      // The top of a long list can be far away.
      case Key.left:
        _isAbove = true;
      case Key.up when _index == 0:
        _isAbove = !isRepeat;
      case Key.up || Key.down:
        final step = _strides.take(isRepeat: isRepeat, count: _total);
        _go(_index + (key == Key.up ? -step : step));
      default:
        break;
    }
  }

  void _go(int index) {
    if (_total == 0) return;
    final next = index.clamp(0, _total - 1);
    if (next == _index) return;
    _index = next;
    // What passes by while a key is held is never asked for.
    _rest?.cancel();
    _rest = Timer(delay('focusDuration'), _draw);
    unawaited(_songs.visit(next));
    _draw();
  }

  MusicStrip get _strip => app.music ??= MusicStrip(app, session);

  void _playFrom(int index) {
    if (session.profile.canPlayMedia) unawaited(_strip.playFrom(_songs, index));
  }
}
