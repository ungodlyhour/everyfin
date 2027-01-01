part of 'pages.dart';

extension Artists on App {
  void artist(Session session, BaseItemDto card, Action back) {
    late _ArtistHead head;
    load(
      () => session.music.getArtist(card.id!, onArtist: (artist) => head.describe(artist)),
      (found) => _ArtistPlace(this, session, found, back).show(),
      back,
      meanwhile: () {
        final page = open('detail artist', back);
        final backdrop = Backdrop(page, session)..show(card.backdrop);
        page.leave = backdrop.dispose;
        _corner(page, session);
        final hero = add(page.root, 'hero');
        head = _ArtistHead(hero, session, card);
        _standAlone(page, hero, size('artistHeight'));
        waiting(page.root);
        return page;
      },
    );
  }
}

/// Who it is. Their photo has its place from the start. How far up the name is depends on what else there is to say, which
/// no card knows, so that waits for the artist.
class _ArtistHead {
  _ArtistHead(web.Element hero, Session session, BaseItemDto artist) {
    final about = add(hero, 'artist-about');
    final photo = add(about, 'cover');
    if (artist.poster case final art?) {
      final side = pixels(size('artistPhoto'));
      picture(photo, art, session, side, side);
    } else {
      add(photo, 'glyph person');
    }
    _words = add(about, 'artist-words');
  }

  late final web.HTMLElement _words;

  void describe(BaseItemDto artist) {
    final overview = plainText(artist.overview ?? '');
    _words.classList.toggle('storied', overview.isNotEmpty);
    add(_words, 'heading', artist.name);
    if (artist.genres.isNotEmpty) add(_words, 'genres type-small', artist.genres.take(3).join(', '));
    if (overview.isNotEmpty) add(_words, 'overview', overview);
  }
}

/// Somebody who makes music: what is known about them and what to do with all of it, then the songs heard most, the
/// albums, the videos and others like them.
class _ArtistPlace {
  _ArtistPlace(this.app, this.session, this._found, this.back);

  final App app;
  final Session session;
  final Action back;
  ArtistPage _found;
  late int _revision = session.library.revision.value;
  Cards? _cards;
  late web.HTMLElement _heart;
  late bool _isFavorite = artist.isFavorite;

  /// Where the highlight is, by the name of the row. Null above the rows.
  String? _row;

  BaseItemDto get artist => _found.artist;

  List<Titles> _newRows() => [
    for (final row in [
      Titles(t('songs'), [..._found.songs.take(size('artistSongs'))], songs: true),
      Titles(
        t('albums'),
        _found.albums,
        square: true,
        // All of these are by the same artist, so the year says more.
        caption: (album) => (title: album.name ?? '', detail: album.productionYear?.toString()),
      ),
      Titles(t('appears_on'), _found.appearsOn, square: true),
      Titles(t('music_videos'), _found.videos, wide: true),
      Titles(t('more_like_this'), _found.similar.where(canListen).toList(), square: true),
    ])
      if (row.items.isNotEmpty) row,
  ];

  void show() {
    final page = app.open('detail artist', back);
    final backdrop = Backdrop(page, session)..show(artist.backdrop);
    final corner = _corner(page, session);
    final hero = add(page.root, 'hero');
    _ArtistHead(hero, session, artist).describe(artist);
    final (buttons, commands) = _addButtons(add(hero, 'actions'));

    final rows = _newRows();
    final cards = _cards = Cards(
      page,
      session,
      _newRemote(rows, buttons.length),
      rows,
      buttons,
      head: size('artistHeight'),
    );
    cards.track.appendChild(hero);
    void place() {
      final row = cards.remote.row;
      corner.concealed = row != 0;
      _row = row == 0 ? null : rows[row - 1].name;
    }

    cards
      ..onAction = (() => commands[cards.remote.column]())
      ..onTitle = ((item) => cards.isAmongSongs ? _playFrom(cards.remote.column) : app.title(session, item, show))
      ..onHold = (item) => app.itemMenu(session, item, show, pageId: cards.isAmongSongs ? artist.id : null);
    page
      ..press = (key) {
        cards.press(key);
        if (page.active) place();
      }
      // Whoever goes through the songs with the key held down wants to stop at the last one.
      ..repeat = ((key) => cards.isAtEndOfSongs(key) ? null : page.press(key))
      ..control = (request) {
        if (request.isPlay) {
          if (cards.remote.row == 0) return _play();
          cards.isAmongSongs ? _playFrom(cards.remote.column) : app.playCard(session, cards.selected, show);
        }
      };
    final stop = session.listening.song.listen((_) => cards.showPlaying());
    page.leave = () {
      stop();
      cards.dispose();
      backdrop.dispose();
    };
    cards.draw();
    place();
    if (_revision != session.library.revision.value) unawaited(_renew(page));
  }

  /// The highlight stays on what it was on, also when that has another place now.
  Remote _newRemote(List<Titles> rows, int buttons) {
    final remote = Remote(
      [buttons, for (final row in rows) row.items.length],
      lists: {
        for (final (i, row) in rows.indexed)
          if (row.songs) i + 1,
      },
    );
    final before = _cards;
    if (before == null) return remote;
    remote.remember(0, before.remote.at(0));
    for (final (i, row) in rows.indexed) {
      final at = before.rows.indexWhere((other) => other.name == row.name);
      if (at < 0) continue;
      final column = before.remote.at(at + 1);
      final same = row.items.indexWhere((item) => item.id == before.rows[at].items[column].id);
      remote.remember(i + 1, same < 0 ? column : same);
    }
    remote.row = rows.indexWhere((row) => row.name == _row) + 1;
    return remote;
  }

  /// What somebody marked or heard elsewhere changes what is here. The page stays as it is until that has come.
  Future<void> _renew(Page page) async {
    final revision = session.library.revision.value;
    try {
      final found = await session.music.getArtist(artist.id!);
      void change() {
        // A menu, the page of a song or somebody on the bar keep it as it is until they are gone.
        if (app.current != page || app.music?.isBusy == true || page.bar?.focused == true) {
          page.whenBrowsing = change;
          return;
        }
        _found = found;
        _revision = revision;
        _isFavorite = artist.isFavorite;
        show();
      }

      change();
    } on ApiException catch (error) {
      app.platform.log.debug('Could not renew the page of an artist: $error');
    }
  }

  (List<web.HTMLElement>, List<Action>) _addButtons(web.Element actions) {
    final buttons = <web.HTMLElement>[];
    final commands = <Action>[];
    web.HTMLElement button(String icon, String label, Action run, [String style = 'button']) {
      final button = add(actions, style);
      add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
      buttons.add(button);
      commands.add(run);
      return button;
    }

    if (_found.songs.isNotEmpty) {
      if (session.profile.canPlayMedia) {
        button('play', t('play'), _play);
        button('shuffle', t('shuffle'), () => unawaited(_strip.shuffle(artist)));
        button('mix', t('instant_mix'), () => unawaited(_strip.playMix(artist)));
      }
      button('queue', t('all_songs'), () => app.songsOf(session, artist, show));
    }
    _heart = button('favoriteBorder', t('favorite'), _toggleFavorite, 'button symbol');
    if (app.hasItemMenu(session, artist)) {
      button('more', t('more'), () => app.itemMenu(session, artist, show, pageId: artist.id), 'button symbol');
    }
    _drawHeart();
    return (buttons, commands);
  }

  void _drawHeart() {
    _heart.classList.toggle('on', _isFavorite);
    _heart.firstElementChild!.className = 'glyph ${_isFavorite ? 'favorite' : 'favoriteBorder'}';
  }

  Future<void> _toggleFavorite() async {
    final isFavorite = _isFavorite = !_isFavorite;
    _drawHeart();
    try {
      await session.library.setFavorite(artist.id!, isFavorite: isFavorite);
    } on ApiException catch (error) {
      app.platform.log.error('Could not mark the artist', error);
      if (app.session == session) app.toasts.show(_explain(error));
      if (_isFavorite != isFavorite) return;
      _isFavorite = !isFavorite;
      _drawHeart();
    }
  }

  MusicStrip get _strip => app.music ??= MusicStrip(app, session);

  void _play() {
    if (_found.songs.isNotEmpty && session.profile.canPlayMedia) unawaited(_strip.playWhole(artist));
  }

  void _playFrom(int index) {
    if (!session.profile.canPlayMedia) return;
    final strip = _strip;
    unawaited(session.listening.playAll(_found.songs, start: index));
    strip.open();
  }
}

extension on Cards {
  bool get isAmongSongs => remote.row > 0 && rows[remote.row - 1].songs;

  bool isAtEndOfSongs(Key key) =>
      isAmongSongs &&
      (key == Key.up && remote.column == 0 || key == Key.down && remote.column + 1 == remote.lengths[remote.row]);

  void showPlaying() => _rows.values.whereType<_SongRows>().forEach((row) => row.showPlaying());
}
