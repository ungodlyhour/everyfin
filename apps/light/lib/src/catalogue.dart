part of 'pages.dart';

class Titles {
  Titles(
    this.name,
    this.items, {
    this.wide = false,
    this.seriesArt = false,
    this.square = false,
    this.latest = false,
    this.episodes = false,
    this.seasons = false,
    this.songs = false,
    this.caption,
    this.credits,
    this.shared,
    this.shelf,
    this.showAll,
    this.dress,
    this.strip = false,
    this.icons,
    this.waiting = false,
    this.note,
    this.coming = false,
  });

  factory Titles.fromShelf(
    Session session,
    Shelf shelf,
    List<BaseItemDto> items, {
    bool showAll = false,
    Dresser? dress,
  }) {
    final kind = switch (shelf.kind) {
      ShelfKind.itemKind => shelf.all!.kinds.first,
      ShelfKind.pinned => items.firstOrNull?.type,
      _ => null,
    };
    final square = switch (shelf.kind) {
      ShelfKind.continueListening => true,
      ShelfKind.latest => const {CollectionType.music, CollectionType.homevideos}.contains(shelf.view?.collectionType),
      _ => const {
        BaseItemKind.playlist,
        BaseItemKind.musicArtist,
        BaseItemKind.musicAlbum,
        BaseItemKind.audio,
        BaseItemKind.liveTvChannel,
        BaseItemKind.photoAlbum,
        BaseItemKind.photo,
      }.contains(kind),
    };
    final wide =
        shelf.isWatching ||
        switch (shelf.kind) {
          ShelfKind.libraries ||
          ShelfKind.onNow ||
          ShelfKind.programmes ||
          ShelfKind.recordings ||
          ShelfKind.recorded ||
          ShelfKind.recordingFolders ||
          ShelfKind.day => true,
          ShelfKind.latest => shelf.view?.collectionType == CollectionType.musicvideos,
          _ => const {
            BaseItemKind.episode,
            BaseItemKind.video,
            BaseItemKind.musicVideo,
            BaseItemKind.studio,
            BaseItemKind.liveTvProgram,
          }.contains(kind),
        };
    final at = shelf.kind == ShelfKind.genre ? 0 : items.length;
    if (showAll) {
      items = [...items]..insert(at, BaseItemDto.of(name: t('show_all')));
    }
    return Titles(
      describeShelf(shelf, today: session.platform.clock.now()),
      items,
      shelf: shelf,
      square: square,
      wide: wide,
      seriesArt: shelf.isWatching && !session.profile.showsEpisodePictures.value,
      latest: shelf.kind == ShelfKind.latest,
      showAll: showAll ? at : null,
      dress: dress,
    );
  }

  final String name;
  final Shelf? shelf;

  /// Says what is on the cards of titles outside the library.
  final Dresser? dress;

  /// A row of buttons, and not of cards.
  final bool strip;

  /// On those buttons.
  final List<String?>? icons;

  /// Small beside the name.
  final String? note;

  /// Its cards hold the place of those that are on their way.
  final bool waiting;

  /// Its cards are episodes that are on their way.
  final bool coming;
  String? get id => shelf?.id;
  final int? showAll;
  final bool square;
  final List<BaseItemDto> items;
  final bool wide;
  final bool seriesArt;
  final bool latest, episodes, seasons, songs;
  final Captioner? caption;
  final List<Credit>? credits;
  final List<Shared>? shared;
  String get shape => credits != null
      ? 'portrait'
      : square
      ? 'square'
      : wide
      ? 'wide'
      : 'poster';

  /// Whether [other] has the same to say, as far as nobody has to ask for what is on its cards.
  bool isLike(Titles other) =>
      name == other.name &&
      note == other.note &&
      items.length == other.items.length &&
      items.indexed.every(
        (at) => at.$2 == other.items[at.$1] || at.$2.id == null && at.$2.name == other.items[at.$1].name,
      ) &&
      (icons ?? const []).join() == (other.icons ?? const []).join();
  int get width => widthOf(shape);
  int get height => heightOf(shape);
  int get extent => switch (this) {
    Titles(strip: true) => size('stripHeight'),
    Titles(seasons: true) => size('seasonsHeight'),
    Titles(songs: true) => size('shelfTitle') + items.length * size('songRow') + size('artistEnd'),
    _ => height + size('shelfTitle') + size('labelHeight') + size('belowShelf'),
  };
}

/// Something in a menu that only the page it is on knows of.
typedef MenuChoice = ({String icon, String label, Action choose});

typedef DetailPlace = ({int row, int column, String? id});

extension Catalogue on App {
  void playCard(Session session, BaseItemDto item, Action back, {bool restart = false}) {
    if (item.isOutside) return playOutside(session, item, back);
    if (item.isRecordingNow && session.profile.canPlayMedia) return watchRecording(session, item, back);
    if (item.type case BaseItemKind.boxSet || BaseItemKind.playlist || BaseItemKind.folder) {
      return playList(session, item, back);
    }
    if (item.isProgramme) return onAir(session, item, back);
    if (!item.canPlay) return;
    if (!session.profile.canPlayMedia) return title(session, item, back);
    if (canListen(item)) {
      final strip = music ??= MusicStrip(this, session);
      return unawaited(strip.playWhole(item));
    }
    load(
      () => session.details.load(item),
      (details) {
        final target = item.isHolder ? details.nextUp : details.version;
        if (target == null) return title(session, item, back);
        watch(session, target, () {
          session.watched();
          back();
        }, position: restart ? Duration.zero : null);
      },
      back,
      describe: item.isHolder ? _explain : problem,
    );
  }

  /// Nothing leads to the page that is about [pageId], where that is the one below.
  void itemMenu(Session session, BaseItemDto item, Action back, {String? pageId, List<MenuChoice> special = const []}) {
    if (item.isOutside) return outsideMenu(session, item, back);
    final form = _choices(current!, item.name ?? '');

    if ((item.canPlay || item.isProgramme) && session.profile.canPlayMedia) {
      final resume = item.resumePosition > Duration.zero;
      form.option('play', resume ? t('resume_now') : t('play'), () {
        // The page of the song comes up over the one that has the menu.
        if (canListen(item)) form.page.back();
        playCard(session, item, back);
      });
      if (resume) form.option('replay', t('play_from_start'), () => playCard(session, item, back, restart: true));
    }
    for (final (:icon, :label, :choose) in special) {
      form.option(icon, label, () {
        form.page.back();
        choose();
      });
    }
    if (item.isProgramme) form.option('info', t('open_details'), () => programme(session, item.id!, back));
    if (item.type == BaseItemKind.photo) {
      form.option('info', t('open_details'), () {
        form.page.back();
        photoInfo(session, item);
      });
    } else if (!item.isSong && !item.isProgramme) {
      form.option('info', t('open_details'), () => title(session, item, back));
    }
    void mark(String icon, String label, Future<UserItemDataDto> Function() work) {
      form.option(
        icon,
        label,
        () => form.submit(() async {
          await work();
          if (form.page.active) back();
        }, describe: _explain),
      );
    }

    if (item.canMarkPlayed) {
      mark(
        item.isPlayed ? 'watched' : 'check',
        item.isPlayed ? t('mark_unwatched') : t('mark_watched'),
        () => session.library.setPlayed(item.id!, isPlayed: !item.isPlayed),
      );
    }
    if (item.canFavorite) {
      mark(
        item.isFavorite ? 'favorite' : 'favoriteBorder',
        item.isFavorite ? t('favorite_remove') : t('favorite_add'),
        () => session.library.setFavorite(item.id!, isFavorite: !item.isFavorite),
      );
    }
    if (session.care.canPut(item)) {
      form.option('home', t('care_more'), () {
        form.page.back();
        unawaited(openCare(session, back, title: item));
      });
    }
    void link(String icon, String label, BaseItemDto to) {
      if (to.id == null || to.id == pageId || to.type == item.type) return;
      form.option(icon, label, () => title(session, to, back));
    }

    link('album', t('go_to_album'), item.albumCard);
    for (final artist in item.artistCards) {
      link('person', t('go_to_artist', {'name': artist.name ?? ''}), artist);
    }
  }
}

web.HTMLImageElement picture(web.Element parent, Artwork art, Session session, int width, int height) {
  if (readOutsideId(art.itemId) == null) {
    final uri = art.uriWithin(session.client, width: width, height: height);
    return _pictureAt(parent, uri, session.platform.missedPictures);
  }
  final image = _picture(parent);
  unawaited(session.outside.show(image, art, width));
  return image;
}

web.HTMLImageElement _pictureAt(web.Element parent, Uri uri, MissedPictures missed) {
  final image = _picture(parent);
  final giveUp = image.onerror;
  void miss(web.Event _) {
    image
      ..onerror = giveUp
      ..remove();
    missed.add(parent, () async {
      if (!await missed.isThere(uri) || !parent.isConnected) return;
      parent.appendChild(image);
      image.src = '$uri';
    });
  }

  return image
    ..onerror = miss.toJS
    ..src = '$uri';
}

web.HTMLImageElement _picture(web.Element parent) {
  final image = add(parent, 'art', null, 'img') as web.HTMLImageElement;
  image.alt = '';
  image.onerror = ((web.Event _) => image.remove()).toJS;
  return image;
}

class Cards {
  Cards(
    this.page,
    this.session,
    this.remote,
    this.rows,
    this.actions, {
    this.head,
    this.above = 0,
    int? width,
    bool bind = true,
  }) : width = width ?? widthOf('canvas') - size('gutter') {
    viewport = add(page.root, 'viewport');
    track = add(viewport, 'track');
    _measure();
    if (bind) {
      page.press = press;
      page.hold = () => onHold?.call(selected);
      page.leave = dispose;
    }
  }

  final int width;

  /// How much is above the rows on a page about one thing, unless that is a title.
  final int? head;

  /// What is above the first row, and goes away with whatever is above the highlight.
  final int above;
  late final web.HTMLElement viewport;

  void dispose() {
    _rest?.cancel();
    _rows.clear((line) => line.remove());
    viewport.remove();
  }

  final Page page;
  final Session session;
  final Remote remote;
  final List<Titles> rows;
  final List<web.HTMLElement> actions;
  final tops = <int>[];
  final _rows = Window<_Row>();
  late final web.HTMLElement track;
  late Action onAction;
  BaseItemDto get selected => rows[remote.row - 1].items[remote.column];
  void Function(BaseItemDto)? onHighlight, onHold;

  /// Hears of each row that comes near the screen.
  void Function(Titles)? onNear;
  late void Function(BaseItemDto) onTitle;

  /// Whether the highlight is on them, and not on something beside them.
  bool Function() isLit = () => true;
  Timer? _rest;
  bool get isDetail => page.root.classList.contains('detail');
  int? _top;
  int _first = 0;
  late int _bottom;

  void press(Key key) {
    if (key == Key.back) return page.back();
    if (key == Key.ok) {
      if (remote.row == 0) return onAction();
      return onTitle(rows[remote.row - 1].items[remote.column]);
    }
    if (key == Key.up && (remote.row == 0 || actions.isEmpty && remote.row == 1)) return page.upToMusic();
    if (remote.move(key)) draw(moving: true);
  }

  void _measure() {
    var offset = above;
    for (final row in rows) {
      tops.add(offset);
      offset += row.extent;
    }
  }

  void append(Iterable<Titles> more) {
    final first = rows.length;
    for (final row in more) {
      tops.add(rows.isEmpty ? above : tops.last + rows.last.extent);
      rows.add(row);
      remote.append(row.items.length);
    }
    if (first < rows.length && (first == 0 || tops[first] < _bottom)) {
      _top = null;
      draw(select: false);
    }
  }

  _Row _newRow(int i) {
    onNear?.call(rows[i]);
    return switch (rows[i]) {
      Titles(strip: true) => _ButtonLine(track, rows[i], tops[i], width),
      Titles(songs: true) => _SongRows(session, track, rows[i], tops[i], width),
      _ => _Line(session, track, rows[i], tops[i], width),
    };
  }

  /// Puts [row] in the place of another one as high. The highlight stays on its title, or comes to what took its place.
  void replace(int index, Titles row) {
    final id = rows[index].items[remote.at(index + 1)].id;
    final heir = id == null ? null : session.played?.heirOf(id) ?? id;
    final column = heir == null ? -1 : row.items.indexWhere((item) => item.id == heir);
    rows[index] = row;
    remote.change(index + 1, row.items.length, column < 0 ? remote.at(index + 1) : column);
    if (!_rows.has(index)) return;
    if (!_rows[index].take(row)) _rows.renew(index, _newRow, (line) => line.remove());
    _rows[index].scroll(remote.at(index + 1));
    if (remote.row == index + 1) {
      draw();
    } else if (_rest?.isActive != true) {
      _pictures();
    }
  }

  /// Puts [row] before the one at [index]. The highlight stays on its title.
  void insert(int index, Titles row) {
    rows.insert(index, row);
    remote.insert(index + 1, row.items.length);
    _rearrange(index);
  }

  /// Takes away a row. A highlight that was on it is on the next one then.
  void removeAt(int index) {
    rows.removeAt(index);
    remote.removeAt(index + 1);
    _rearrange(index);
  }

  /// Makes everything from [index] on anew. What is above stays as it is.
  void _rearrange(int index) {
    _rows.dropFrom(index, (line) => line.remove());
    tops.clear();
    _measure();
    _top = null;
    draw();
  }

  /// What is said about the titles in sight may have changed.
  void refresh() {
    for (final row in _rows.values) {
      row.refresh();
    }
  }

  void draw({bool moving = false, bool? select}) {
    if (rows.isEmpty && actions.isEmpty) return;
    final index = remote.row == 0 ? 0 : remote.row - 1;
    final home = page.root.classList.contains('home');
    var inset = home ? size('rowsTop') : size('topBar');
    if (isDetail) {
      final first = head ?? size('detailHeight') + size('buttonsHeight') + size('detailSpace');
      inset = remote.row == 0 ? first : size('peek');
      final y = remote.row == 0 ? inset : inset - tops[index];
      track.style.transform = 'translateY(${y}px)';
    }
    if (rows.isNotEmpty && (index != _top || isDetail && _bottom != tops[index] + heightOf('canvas') - inset)) {
      _top = index;
      final top = tops[index];
      if (!isDetail) track.style.transform = 'translateY(-${top}px)';
      _bottom = top + heightOf('canvas') - inset;
      // Reversing direction on Home should not have to decode the same
      // covers again. Keep up to three screens of visited rows, without
      // making any cards or requesting pictures ahead of the viewport.
      const history = 6;
      _first = home ? _first.clamp(index - history + 2, index) : index - 1;
      final end = home ? _first + history : index + 2;
      _rows.show(
        [
          for (var i = _first; i < index; i++)
            if (i >= 0 && (isDetail || _rows.has(i))) i,
          for (var i = index; i < rows.length; i++)
            if (tops[i] < _bottom || i < end && _rows.has(i)) i,
        ],
        (i) {
          final line = _newRow(i);
          if (!moving && i == index && !isDetail) line.load(remote.at(i + 1));
          return line;
        },
        (line) => line.remove(),
      );
    }
    if (remote.row == 0) {
      page.select(actions[remote.column]);
    } else {
      final row = _rows[index];
      row.scroll(remote.column);
      if (select ?? isLit()) {
        page.select(row.at(remote.column));
        if (selected.id != null && !rows[index].strip) onHighlight?.call(selected);
      }
    }
    _rest?.cancel();
    if (moving) {
      _rest = Timer(delay('restDelay'), _pictures);
    } else {
      _pictures();
    }
  }

  void _pictures() {
    if (_top == null) return;
    for (var i = _top!; i < rows.length && tops[i] + size('shelfTitle') < _bottom; i++) {
      _rows[i].load(remote.at(i + 1));
    }
  }
}

abstract interface class _Row {
  web.HTMLElement at(int column);
  void scroll(int focus);
  void load(int focus);
  void refresh();

  /// Shows what is new about the same titles. Returns false for other ones, which need another row.
  bool take(Titles latest);
  void remove();
}

class _Line implements _Row {
  _Line(this.session, web.Element parent, this.titles, this.top, this.extent) : root = add(parent, 'row') {
    root.style.top = '${top}px';
    if (!titles.seasons) {
      final title = add(root, 'row-title type-heading', titles.name);
      if (titles.note case final note?) add(title, 'row-note type-small', '   $note', 'span');
    }
    track = add(root, 'track');
  }

  @override
  web.HTMLElement at(int column) => cards[column].root;

  @override
  void refresh() {
    for (final card in cards.values) {
      card.refresh();
    }
  }

  @override
  bool take(Titles latest) {
    final (before, now) = (titles.items, latest.items);
    if (titles.waiting ||
        latest.waiting ||
        titles.name != latest.name ||
        titles.note != latest.note ||
        before.length != now.length)
      return false;
    if (now.indexed.any((at) => at.$2.id != before[at.$1].id)) return false;
    titles = latest;
    for (var i = 0; i < now.length; i++) {
      if (!cards.has(i)) continue;
      cards[i].titles = latest;
      if (now[i] != before[i]) cards.renew(i, _newCard, (card) => card.remove());
    }
    return true;
  }

  _Card _newCard(int i) => _Card(session, track, titles, titles.items[i], i, _step);

  int get _step => titles.seasons ? size('navWidth') + size('gap') : titles.width + size('cardGap');

  final web.HTMLElement root;
  Titles titles;
  final int top;
  final Session session;
  final int extent;
  late final web.HTMLElement track;
  final cards = Window<_Card>();
  Strip? _strip;

  @override
  void scroll(int focus) {
    final strip = Strip(
      count: titles.items.length,
      step: _step,
      extent: extent,
      focus: focus,
      alignStart: true,
      margin: size('gutter'),
    );
    if (_strip?.offset == strip.offset) return;
    _strip = strip;
    track.style.transform = 'translateX(-${strip.offset}px)';
    cards.show(strip.kept, _newCard, (card) => card.remove());
  }

  @override
  void load(int focus) {
    if (_strip == null) scroll(focus);
    final strip = _strip!;
    for (var i = strip.first; i < strip.end; i++) {
      cards[i].load(session);
    }
  }

  @override
  void remove() {
    cards.clear((card) => card.remove());
    root.remove();
  }
}

class _Card {
  _Card(this.session, web.Element parent, this.titles, this.item, this.index, num step, {int? columns})
    : root = add(parent, 'card') {
    root.style.left = '${step * (columns == null ? index : index % columns)}px';
    if (titles.seasons) {
      root.classList.add('season');
      if (titles.icons?[index] case final icon?) add(root, 'glyph $icon');
      root.appendChild(web.Text(item.name ?? ''));
      return;
    }
    root.style.width = '${titles.width}px';
    root.style.setProperty('--frameHeight', '${titles.height}px');
    frame = add(root, 'frame');
    if (titles.showAll == index) {
      frame.classList.add('all');
      add(frame, 'glyph look');
      add(frame, 'type-label', item.name);
      return;
    }
    if (titles.waiting) return;
    if (titles.dress?.call(item) case final dress?) {
      _putOn(dress);
      return;
    }
    final now = item.isProgramme || item.isRecordingNow ? session.liveTv.now() : null;
    final shared = titles.shared?[index];
    if (shared != null) {
      final kind = switch (shared.kind) {
        SharedKind.genre => t('genre'),
        SharedKind.studio => t('studio'),
        SharedKind.tag => t('tag'),
      };
      final shade = add(frame, 'shared');
      add(shade, 'glyph ${shared.kind.name}');
      add(shade, 'type-heading', shared.name);
      add(root, 'caption type-small', "$kind · ${plural('titles', shared.count)}");
      return;
    }
    if (titles.credits case final credits?) {
      add(frame, 'placeholder glyph person');
      add(root, 'caption type-small', item.name);
      add(root, 'note type-detail', describeCredit(credits[index]));
      return;
    }
    // Genres of music seldom have a picture, so their name becomes one.
    if (item.type == BaseItemKind.musicGenre && item.poster == null) {
      frame.style.background = toneOf(item.name ?? '');
      add(add(frame, 'name-picture'), 'type-heading', item.name);
      return;
    }
    final caption = now != null
        ? captionOnAir(item, now)
        : titles.episodes
        ? captionInSeries(item)
        : (titles.caption ?? captionAnywhere)(item);
    final isRound = titles.square && item.type == BaseItemKind.musicArtist;
    if (isRound) root.classList.add('round');
    final label = item.type == BaseItemKind.person
        ? add(frame, 'placeholder glyph person')
        : add(frame, 'placeholder type-small', isRound ? '' : caption.title);
    final icon = titles.shelf?.kind == ShelfKind.recordingFolders
        ? 'folder'
        : switch (item.type) {
            BaseItemKind.boxSet => 'collection',
            BaseItemKind.playlist => 'queue',
            BaseItemKind.folder => 'folder',
            BaseItemKind.studio => 'movie',
            BaseItemKind.photo || BaseItemKind.photoAlbum => 'photo',
            BaseItemKind.musicArtist => 'person',
            _ => null,
          };
    if (icon != null && item.poster == null) {
      label.classList.add('missing-cover');
      add(label, 'glyph $icon');
    }
    if (item.timerId != null || item.seriesTimerId != null || item.isRecordingNow) {
      _planMark(frame, RecordingPlan.single);
    } else if (titles.latest) {
      if ((item.childCount ?? 0) > 1) add(frame, 'badge type-count', formatNumber(item.childCount!));
    } else if (!item.isMusic) {
      if (item.isPlayed) {
        add(frame, 'badge glyph watched');
      } else if (item.unplayedCount > 0) {
        add(frame, 'badge type-count', formatNumber(item.unplayedCount));
      }
    }
    final progress = now != null ? item.airingProgress(now) : item.progress;
    if (progress != null) _done = add(add(frame, 'progress'), 'done')..style.width = '${progress * 100}%';
    add(root, 'caption type-small', caption.title);
    if (caption.detail != null) add(root, 'note type-detail', caption.detail);
  }

  Titles titles;
  final BaseItemDto item;
  final int index;
  final web.HTMLElement root;
  late final web.HTMLElement frame;
  final Session session;
  web.HTMLImageElement? _image;
  web.HTMLElement? _done;
  Dress? _dress;
  List<web.HTMLElement> _worn = const [];

  void _putOn(Dress dress) {
    _dress = dress;
    for (final old in _worn) {
      old.remove();
    }
    final (:caption, :sign, :progress, :number) = dress;
    final line = progress == null ? null : add(frame, 'progress');
    if (line != null) add(line, 'done').style.width = '${progress! * 100}%';
    final name = number == null
        ? add(frame, 'placeholder type-small', caption.title)
        : add(frame, 'placeholder number type-heading', '$number');
    frame.insertBefore(name, frame.firstChild);
    _worn = [
      name,
      ?line,
      if (sign != null) add(frame, 'sign glyph ${signIcon(sign)}'),
      add(root, 'caption type-small', caption.title),
      if (caption.detail case final detail?) add(root, 'note type-detail', detail),
    ];
  }

  void refresh() {
    if (item.isProgramme || item.isRecordingNow) {
      final progress = item.airingProgress(session.liveTv.now());
      if (progress != null) _done?.style.width = '${progress * 100}%';
    }
    if (_dress == null) return;
    final dress = titles.dress!(item)!;
    if (dress != _dress) _putOn(dress);
  }

  void load(Session session) {
    if (_image != null || titles.seasons || titles.waiting) return;
    final art = titles.wide ? (titles.seriesArt ? item.seriesWide : item.wide) : item.poster ?? item.wide;
    if (art != null) _image = picture(frame, art, session, pixels(titles.width), pixels(titles.height));
  }

  void remove() {
    _image?.removeAttribute('src');
    root.remove();
  }
}
