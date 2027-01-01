part of 'pages.dart';

extension AlbumPages on App {
  /// It opens with its songs, and what is further down comes once it is there.
  void album(Session session, BaseItemDto card, Action back) {
    _AlbumPlace? place;
    load(
      () {
        final songs = Completer<_AlbumPlace>();
        session.music
            .getAlbum(card.id!, onTracks: (found) => songs.complete(place = _AlbumPlace(this, session, found, back)))
            .then((found) => place!.take(found))
            .onError<Exception>(songs.completeError);
        return songs.future;
      },
      (place) => place.show(),
      back,
      meanwhile: _AlbumPlace(this, session, AlbumPage(album: card, tracks: const []), back).wait,
    );
  }
}

/// An album: its cover and what to do with it on one side, its songs on the other, related music below. AlbumScreen in the
/// client.
class _AlbumPlace {
  _AlbumPlace(this.app, this.session, this._found, this.back);

  final App app;
  final Session session;
  final Action back;
  AlbumPage _found;
  late int _revision = session.library.revision.value;
  Page? _page;
  late web.HTMLElement _face, _track;
  Cards? _cards;
  final _commands = <Action>[];
  final _songs = Window<_SongLine>();
  final _strides = RowStrides();

  /// On the song that plays, if it is one of these.
  late int _index = max(0, _tracks.indexWhere((track) => track.id == session.listening.song.value?.id));

  /// The side the remote was on last, to come back to from below.
  bool _isAmongSongs = false;

  BaseItemDto get _album => _found.album;
  List<BaseItemDto> get _tracks => _found.tracks;
  late Map<int, int> _discs = mapDiscs(_tracks);

  /// The last song has to be in sight on a low page as well.
  int get _height => min(size('albumHeight'), heightOf('canvas'));
  MusicStrip get _strip => app.music ??= MusicStrip(app, session);

  void _adopt(AlbumPage found) {
    _found = found;
    _discs = mapDiscs(found.tracks);
    _index = _index.clamp(0, max(0, _tracks.length - 1));
  }

  void take(AlbumPage found) {
    _adopt(found);
    if (_cards case final cards? when _page!.active && cards.rows.isEmpty) cards.append(_rows());
  }

  List<Titles> _rows() => [
    for (final row in [
      Titles(t('more_from', {'artist': _album.mainArtist?.name ?? ''}), _found.moreFromArtist, square: true),
      Titles(t('music_videos'), _found.videos, wide: true),
      Titles(t('more_like_this'), _found.similar, square: true),
    ])
      if (row.items.isNotEmpty) row,
  ];

  /// What the card of the album knows, while its songs are on their way.
  Page wait() {
    final hero = _begin();
    _addAbout(hero, [?_album.productionYear?.toString()]);
    waiting(add(hero, 'album-songs'));
    _standAlone(_page!, hero, _height);
    return _page!;
  }

  web.HTMLElement _begin() {
    final page = _page = app.open('detail album', back);
    if (_album.poster case final art?) {
      final uri = art.uri(session.client, width: size('glowWidth'), blur: size('glowBlur'));
      page.root.appendChild(
        _carried.claim(uri) ?? (web.HTMLImageElement()..src = '$uri')
          ..className = 'glow',
      );
    }
    _face = _corner(page, session);
    return add(page.root, 'hero')
      ..style.top = '-${_height}px'
      ..style.height = '${_height}px';
  }

  void show() {
    _found = _after(session.library.change);
    final hero = _begin();
    final page = _page!;
    final side = _addAbout(hero, _facts);
    _addSound(side);
    final buttons = _addButtons(add(side, 'actions'));
    final list = add(hero, 'album-songs');
    _track = add(list, 'track');
    if (_tracks.isEmpty) add(list, 'split-empty type-heading', t('library_empty'));
    _addHeadings();

    final rows = _rows();
    final before = _cards?.remote;
    final remote = Remote([
      buttons.length,
      for (final row in rows) row.items.length,
    ], row: min(before?.row ?? 0, rows.length));
    for (var row = 0; row < min(remote.lengths.length, before?.lengths.length ?? 0); row++) {
      remote.remember(row, before!.at(row));
    }
    final cards = _cards = Cards(page, session, remote, rows, buttons, head: _height)
      ..onTitle = ((item) => app.title(session, item, show))
      ..onAction = () => _commands[remote.column]();
    cards.track.appendChild(hero);
    final stop = session.listening.song.listen((_) => _showPlaying());
    page
      ..press = _press
      ..repeat = ((key) => _press(key, isRepeat: true))
      ..hold = _openMenu
      ..control = (request) {
        if (!request.isPlay) return;
        cards.remote.row > 0 ? app.playCard(session, cards.selected, show) : _playFrom(_isAmongSongs ? _index : 0);
      }
      ..leave = () {
        stop();
        _songs.clear((song) => song.remove());
        cards.dispose();
      };
    cards.draw();
    _draw();
    if (_revision != session.library.revision.value) unawaited(_renew());
  }

  web.HTMLElement _addAbout(web.Element hero, List<String> facts) {
    final side = add(hero, 'album-side');
    final cover = size('albumSize');
    _addCover(side, session, _album.poster, 'album', width: cover, height: cover);
    add(side, 'name type-title', _album.name);
    add(side, 'album-artist type-heading', _album.artistLine);
    add(side, 'album-facts type-small', facts.join('   '));
    return side;
  }

  void _addSound(web.Element side) {
    final badges = session.preferences.hasFileBadges.value
        ? describeSongs([
            for (final track in _tracks)
              track.mediaStreams.where((stream) => stream.type == MediaStreamType.audio).firstOrNull,
          ])
        : const <FileBadge>[];
    if (badges.isNotEmpty) _addBadges(side, badges);
  }

  List<String> get _facts {
    final length = _tracks.fold(Duration.zero, (sum, track) => sum + (track.runtime ?? Duration.zero));
    return [
      if (_album.productionYear case final year?) '$year',
      plural('song_count', _tracks.length),
      if (length > Duration.zero) formatRuntime(length),
      ?_album.genres.firstOrNull,
    ];
  }

  List<web.HTMLElement> _addButtons(web.Element actions) {
    final buttons = <web.HTMLElement>[];
    _commands.clear();
    void button(String icon, String label, Action run, [String style = 'symbol']) {
      final button = add(actions, 'button $style $icon');
      add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
      buttons.add(button);
      _commands.add(run);
    }

    if (_tracks.isNotEmpty && session.profile.canPlayMedia) {
      button('play', t('play'), () => _playFrom(0), '');
      button('shuffle', t('shuffle'), () => unawaited(_strip.shuffle(_album)));
      button('mix', t('instant_mix'), () => unawaited(_strip.playMix(_album)));
    }
    button(_album.isFavorite ? 'favorite' : 'favoriteBorder', t('favorite'), _toggleFavorite);
    if (app.hasItemMenu(session, _album)) {
      button('more', t('more'), () => app.itemMenu(session, _album, show, pageId: _album.id));
    }
    return buttons;
  }

  void _playFrom(int index) {
    if (_tracks.isEmpty || !session.profile.canPlayMedia) return;
    final strip = _strip;
    unawaited(session.listening.playAll(_tracks, start: index));
    strip.open();
  }

  void _toggleFavorite() =>
      unawaited(_alter(_page!, () => session.library.setFavorite(_album.id!, isFavorite: !_album.isFavorite), show));

  /// What somebody has just marked is seen before the server has said the rest anew.
  AlbumPage _after(LibraryChange change) {
    List<BaseItemDto> all(List<BaseItemDto> items) => [...items.map(change.applyTo)];
    return AlbumPage(
      album: change.applyTo(_album),
      tracks: all(_tracks),
      moreFromArtist: all(_found.moreFromArtist),
      similar: all(_found.similar),
      videos: all(_found.videos),
    );
  }

  /// How far down the song at [index] is, below the headings of the discs up to it.
  int _topOf(int index) =>
      size('albumTop') +
      index * size('songRow') +
      _discs.keys.where((first) => first <= index).length * size('songHeading');

  void _addHeadings() {
    for (final MapEntry(key: index, value: disc) in _discs.entries) {
      add(_track, 'song-heading type-label', t('disc', {'number': disc})).style.top =
          '${_topOf(index) - size('songHeading')}px';
    }
  }

  /// The highlight is near the middle. Without headings no song is cut in half at the top.
  int get _offset {
    final step = size('songRow');
    final middle = _topOf(_index) + (step - _height) / 2;
    final end = _topOf(_tracks.length - 1) + step + size('albumEnd');
    final offset = _discs.isEmpty ? (middle / step).round() * step : middle.round();
    return offset.clamp(0, max(0, end - _height));
  }

  void _draw() {
    final cards = _cards!;
    final isHere = cards.remote.row == 0;
    if (_tracks.isNotEmpty) {
      final offset = _offset;
      final step = size('songRow');
      final hasArtist = hasGuests(_album, _tracks);
      _track.style.transform = 'translateY(-${offset}px)';
      _songs.show(
        [
          for (var i = 0; i < _tracks.length; i++)
            if (_topOf(i) + 2 * step > offset && _topOf(i) - step < offset + _height) i,
        ],
        (i) => _SongLine(
          _track,
          _tracks[i],
          i,
          number: _tracks[i].indexNumber ?? i + 1,
          hasArtist: hasArtist,
          hasAlbum: false,
          top: _topOf(i),
        )..showPlaying(session),
        (song) => song.remove(),
      );
      if (isHere && _isAmongSongs) _page!.select(_songs[_index].root);
    }
    _face.concealed = !isHere;
  }

  void _showPlaying() {
    for (final song in _songs.values) {
      song.showPlaying(session);
    }
  }

  void _press(Key key, {bool isRepeat = false}) {
    final cards = _cards!;
    if (key == Key.back) return back();
    if (cards.remote.row == 0 && _isAmongSongs) {
      if (!_pressSongs(key, isRepeat: isRepeat)) return;
    } else if (cards.remote.row == 0 && key == Key.right && cards.remote.column + 1 == cards.actions.length) {
      _isAmongSongs = _tracks.isNotEmpty;
    } else {
      cards.press(key);
    }
    if (_page!.active) _draw();
  }

  /// Returns whether there is something else to show on this page.
  bool _pressSongs(Key key, {required bool isRepeat}) {
    final cards = _cards!;
    switch (key) {
      case Key.ok:
        _playFrom(_index);
        return false;
      case Key.left:
        _isAmongSongs = false;
        cards.draw();
      // Whoever flies to the end with the key held down wants to stop there.
      case Key.up when _index == 0:
        if (!isRepeat) _page!.upToMusic();
        return false;
      case Key.down when _index + 1 == _tracks.length:
        if (isRepeat) return false;
        cards.press(key);
      case Key.up || Key.down:
        final step = _strides.take(isRepeat: isRepeat, count: _tracks.length);
        _index = (_index + (key == Key.up ? -step : step)).clamp(0, _tracks.length - 1);
      default:
        return false;
    }
    return true;
  }

  void _openMenu() {
    final cards = _cards!;
    if (cards.remote.row > 0) return app.itemMenu(session, cards.selected, show);
    if (_isAmongSongs) app.itemMenu(session, _tracks[_index], show, pageId: _album.id);
  }

  /// What somebody marked or heard elsewhere. The page stays as it is until that has come.
  Future<void> _renew() async {
    final page = _page!;
    final revision = session.library.revision.value;
    try {
      final found = await session.music.getAlbum(_album.id!);
      page.whenInFront(() {
        _revision = revision;
        _adopt(found);
        show();
      });
    } on Exception catch (error) {
      session.platform.log.debug('Could not renew the page of an album: $error');
    }
  }
}
