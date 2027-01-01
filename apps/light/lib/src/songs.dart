part of 'pages.dart';

extension SongsOf on App {
  /// Every song of an artist, in the order of somebody's choice.
  void songsOf(Session session, BaseItemDto whole, Action back) => _SongList(this, session, whole, back).open();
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

class _SongList with _Narrowing {
  _SongList(this.app, this.session, this.whole, this.back);

  final App app;
  final Session session;

  /// Whose songs these are.
  final BaseItemDto whole;
  final Action back;
  late final _sort = session.music.sortOf(null, MusicKind.songs);
  late final _isReversed = session.music.isReversed(null, MusicKind.songs);
  late var _query = MusicQuery(MusicKind.songs, artistId: whole.id, sort: _sort.value, isReversed: _isReversed.value);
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
  late final filters = session.music.filterOptions(_query);
  @override
  List<FilterGroup> get filterGroups => _query.kind.filterGroups;
  @override
  FilterChoices get choices => _query.choices;
  @override
  void narrow(FilterChoices choices) => _change(_query.copyWith(choices: choices));
  @override
  void reset() => narrow(const FilterChoices());

  int get _total => _songs.total ?? 0;

  void _change(MusicQuery query) {
    _query = query;
    _index = 0;
    open();
  }

  void open() {
    _songs = session.music.list(_query);
    _revision = session.library.revision.value;
    show();
  }

  void show() {
    page = app.open('songs', back);
    menu = _Options(page, 'library-options');
    avatar(add(page.root, 'corner'), session, session.account);
    add(page.root, 'songs-name type-title', whole.name);
    final bar = add(page.root, 'tools');
    _bar = add(bar, 'tool-buttons');
    _count = add(bar, 'count type-small');
    _area = add(page.root, 'song-lines');
    _track = add(_area, 'track');
    _note = add(_area, 'empty type-heading');
    _tools.clear();
    final stops = [_songs.revision.listen((_) => _draw()), session.listening.song.listen((_) => _draw())];
    page
      ..press = _press
      ..repeat = ((key) => _press(key, isRepeat: true))
      ..hold = (() => _songs[_index] == null ? null : app.itemMenu(session, _songs[_index]!, show))
      ..onChannel = ((direction) => _isAbove ? null : _go(_index - direction * _linesInSight))
      ..control = (request) {
        if (request.isPlay) _playFrom(_index);
      }
      ..leave = () {
        _rest?.cancel();
        for (final stop in stops) {
          stop();
        }
        _lines.clear((line) => line.remove());
      };
    if (_revision != session.library.revision.value) {
      _revision = session.library.revision.value;
      // The server would mix them once more.
      if (_query.sort != MusicSort.random) _songs.refresh(firstOnly: true);
    }
    unawaited(_songs.visit(_index));
    _draw();
  }

  void _addTools() {
    final hasSongs = _total > 0;
    final icon = _query.sort == MusicSort.random
        ? 'sort'
        : _query.order == SortOrder.ascending
        ? 'ascending'
        : 'descending';
    final tools = [
      if (hasSongs && session.profile.canPlayMedia) ...[
        (id: 'play', icon: 'play', label: t('play'), isOn: false, run: () => _playFrom(0)),
        (
          id: 'shuffle',
          icon: 'shuffle',
          label: t('shuffle'),
          isOn: false,
          run: () => unawaited(_strip.playMixed(_query)),
        ),
        if (choices.isEmpty)
          (id: 'mix', icon: 'mix', label: t('instant_mix'), isOn: false, run: () => unawaited(_strip.playMix(whole))),
      ],
      (
        id: 'sort',
        icon: icon,
        label: "${t('sort')}: ${describeMusicSort(_query.sort)}",
        isOn: false,
        run: _chooseOrder,
      ),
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
    _note.textContent = '';
    if (_total > 0) return;
    if (_songs.failure case final failure?) return _sign(_note, failure);
    if (_songs.total != null && !choices.isEmpty) return _offer(_note, t('list_no_match'), t('filter_reset'));
    _note.textContent = _songs.total == null ? '…' : t('library_empty');
  }

  void _draw() {
    if (!page.active) return;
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
    if (!menu.open) {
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
      return;
    }
    if (key == Key.back) return back();
    _isAbove ? _pressAbove(key) : _pressSongs(key, isRepeat: isRepeat);
    if (page.active) _draw();
  }

  void _pressAbove(Key key) {
    switch (key) {
      case Key.up:
        page.upToMusic();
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

  void _chooseOrder() {
    final sorts = _query.kind.sorts;
    menu.show(t('sort'), [
      for (final sort in sorts)
        (
          name: describeMusicSort(sort),
          on: sort == _query.sort,
          choose: () {
            _sort.value = sort;
            _isReversed.value = sort == _query.sort && !_query.isReversed;
            _change(_query.copyWith(sort: sort, isReversed: _isReversed.value));
          },
        ),
    ], detail: (i) => sorts[i] == _query.sort && sorts[i] != MusicSort.random ? t('sort_turn') : null);
  }

  MusicStrip get _strip => app.music ??= MusicStrip(app, session);

  void _playFrom(int index) {
    if (session.profile.canPlayMedia) unawaited(_strip.playFrom(_songs, index));
  }
}
