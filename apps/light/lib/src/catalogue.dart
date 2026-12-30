part of 'pages.dart';

class Titles {
  Titles(this.name, this.items, {this.wide = false, this.seriesArt = false, this.square = false, this.id});

  final String name;
  final String? id;
  final bool square;
  final List<BaseItemDto> items;
  final bool wide;
  final bool seriesArt;
  int get width => wide ? 393 : 219;
  int get height => square
      ? width
      : wide
      ? 221
      : 329;
  int get extent => height + 164;

  String label(BaseItemDto item) => seriesArt ? item.seriesName ?? item.name ?? '' : item.name ?? '';
}

String heading(Shelf shelf) => switch (shelf.kind) {
  ShelfKind.latest => t('latest_in', {'library': shelf.view?.name ?? shelf.name ?? ''}),
  ShelfKind.continueWatching => t('continue_watching'),
  ShelfKind.keepWatching => t('keep_watching'),
  ShelfKind.nextUp => t('next_up'),
  _ => shelf.name ?? t('suggestions'),
};

/// Where the bar above Home leads.
typedef Place = ({String name, void Function(Action back) open});

typedef DetailPlace = ({int row, int column, String? id});

extension Catalogue on App {
  List<Place> placesOf(Session session) => [
    (name: session.account.userName, open: people),
    (name: t('settings'), open: (back) => settings(session, back)),
    (name: t('search'), open: (back) => searchPage(session, back)),
  ];

  void home(Session session) {
    var rows = <Titles>[];
    Remote? previous;
    void present(List<Shelf> shelves) {
      final before = rows;
      rows = [];
      for (final shelf in shelves) {
        final items = shelf.items.value?.where((item) => platform.canOpen(item) || canListen(item)).toList();
        if (items == null || items.isEmpty) continue;
        rows.add(
          Titles(
            heading(shelf),
            items,
            id: shelf.id,
            wide: shelf.isWatching,
            seriesArt: shelf.isWatching && !session.profile.showsEpisodePictures.value,
          ),
        );
      }
      final places = placesOf(session);
      final firstLibrary = places.length;
      final views = session.views.where(canBrowse).toList();
      for (final view in views) {
        places.add((name: view.name ?? '', open: (back) => libraryPage(session, view, back)));
      }
      var offeredLive = false;
      final remote = Remote([places.length, for (final row in rows) row.items.length], row: rows.isEmpty ? 0 : 1);
      if (previous case final old?) {
        remote.row = old.row.clamp(0, rows.length);
        remote.remember(0, old.at(0));
        for (final (i, row) in rows.indexed) {
          final j = before.indexWhere((earlier) => earlier.id == row.id);
          if (j < 0) continue;
          if (old.row == j + 1) remote.row = i + 1;
          final column = old.at(j + 1);
          final id = before[j].items[column].id;
          final heir = id == null ? null : session.played?.heirOf(id);
          final found = row.items.indexWhere((item) => item.id == (heir ?? id));
          remote.remember(i + 1, found < 0 ? column : found);
        }
      }
      previous = remote;
      final played = session.played;
      void show() {
        final pending = session.refreshingHome;
        if (played != session.played && pending == null) return present(session.home.shelves.visible.value ?? []);
        final page = open('home', askExit);
        logo(page.root);
        final bar = add(page.root, 'bar');
        final buttons = [for (final place in places) add(bar, 'button', place.name)];
        buttons[places.indexWhere((place) => place.name == t('search'), 1)].setAttribute('data-search', '');
        for (final (i, view) in views.indexed) {
          buttons[firstLibrary + i].setAttribute('data-library', view.collectionType?.value ?? '');
        }
        if (rows.isEmpty) add(page.root, 'empty', t('library_empty'));
        final cards = Cards(page, session, remote, rows, buttons);
        cards.onAction = () => places[remote.column].open(show);
        cards.onTitle = (item) => title(session, item, show);
        cards.draw(moving: remote.row == 0);
        pending?.then((_) {
          if (page.active) present(session.home.shelves.visible.value ?? []);
        });
        if (!offeredLive)
          offerLive(session, page, (place) {
            offeredLive = true;
            places.add(place);
            buttons.add(add(bar, 'button', place.name));
            remote.lengths[0] = places.length;
          });
        if (const String.fromEnvironment('MEASURE') != '') _mark('home');
      }

      show();
    }

    load(session.loadHome, present, () => people(askExit));
  }

  void title(Session session, BaseItemDto item, Action back, {BaseItemDto? next, DetailPlace? place}) {
    if (canListen(item)) return musicPage(session, item, back);
    if (item.type == BaseItemKind.season) {
      load(() => session.details.loadSeason(item), (answer) {
        final items = answer.episodes.where(platform.canOpen).toList();
        final start = items.indexWhere((episode) => episode.id == next?.id);
        final row = Titles(t('episodes'), items, wide: true);
        detail(session, answer.season, back, related: row, initial: start, place: place);
      }, back);
      return;
    }
    load(
      () async {
        final (details, _) = await (session.details.load(item), session.profile.load()).wait;
        final seasons = details.item.type == BaseItemKind.series
            ? await session.library.getSeasons(details.item.id!)
            : <BaseItemDto>[];
        return (details, seasons.where(platform.canOpen).toList());
      },
      (answer) {
        final (details, seasons) = answer;
        final episode = details.item.type == BaseItemKind.episode;
        final following = episode && next?.id != item.id ? next : null;
        final nextUp = details.nextUp;
        detail(
          session,
          details.item,
          back,
          target: details.item.isHolder ? nextUp : details.version,
          following: following ?? details.following,
          preferNext: following != null,
          related: seasons.isEmpty ? null : Titles(t('seasons'), seasons),
          initial: nextUp == null ? 0 : findSeason(seasons, nextUp),
          place: place,
        );
      },
      back,
    );
  }

  void detail(
    Session session,
    BaseItemDto item,
    Action back, {
    BaseItemDto? target,
    Titles? related,
    int initial = 0,
    DetailPlace? place,
    BaseItemDto? following,
    bool preferNext = false,
  }) {
    final rows = [if (related != null && related.items.isNotEmpty) related];
    final canPlay = target != null && target.canPlay && session.profile.canPlayMedia;
    final hasNext = canPlay && following != null && platform.canOpen(following);
    final remote = Remote([
      hasNext ? 2 : 1,
      for (final row in rows) row.items.length,
    ], column: hasNext && preferNext ? 1 : 0);
    if (rows.isNotEmpty) {
      final found = rows.first.items.indexWhere((item) => item.id == place?.id);
      remote.remember(1, found >= 0 ? found : place?.column ?? initial);
      if (!canPlay || place?.row == 1) remote.row = 1;
    }
    final played = session.played;
    void show() {
      if (played != session.played) {
        final column = rows.isEmpty ? 0 : remote.at(1);
        final last = session.played;
        final id = switch (item.type) {
          BaseItemKind.season => last?.item.id,
          BaseItemKind.series => last?.upNext?.seasonId ?? last?.item.seasonId,
          _ => null,
        };
        title(
          session,
          item,
          back,
          next: last?.upNext,
          place: (row: remote.row, column: column, id: id ?? rows.firstOrNull?.items[column].id),
        );
        return;
      }
      final page = open('detail', back);
      final hero = add(page.root, rows.isEmpty ? 'hero single' : 'hero');
      final art = add(hero, 'cover');
      final cover = item.poster ?? item.wide;
      if (cover != null) picture(art, cover, session, rows.isEmpty ? 466 : 306, rows.isEmpty ? 699 : 459);
      final copy = add(hero, 'copy');
      final top = [item.seriesName, item.episodeCode].nonNulls.join('   ·   ');
      if (top.isNotEmpty) add(copy, 'eyebrow', top);
      add(copy, 'heading', item.name);
      add(
        copy,
        'facts',
        [
          if (item.productionYear case final int year) '$year',
          if (item.runtime case final Duration length) timeOf(length),
          ?item.officialRating,
          ...item.genres.take(3),
        ].join('   ·   '),
      );
      add(copy, 'overview', plainText(item.overview ?? ''));
      final actions = add(copy, 'actions');
      final resume = target?.resumePosition ?? Duration.zero;
      final label = resume > Duration.zero ? t('resume', {'position': timeOf(resume)}) : t('play');
      final button = add(actions, canPlay ? 'button play' : 'button', canPlay ? label : t('back'));
      if (target?.episodeCode case final String code when item.type == BaseItemKind.series) {
        add(actions, 'following', '$code    ${target?.name ?? ''}');
      }
      final cards = Cards(page, session, remote, rows, [
        button,
        if (hasNext) add(actions, 'button following', t('next_episode')),
      ]);
      cards.onAction = () {
        if (!canPlay) return back();
        watch(session, remote.column == 1 ? following! : target, () {
          session.watched();
          show();
        });
      };
      if (canPlay) {
        page.control = (request) {
          if (request case ControlPress(button: ControlButton.play || ControlButton.playPause) when remote.row == 0) {
            cards.onAction();
          }
        };
      }
      cards.onTitle = (chosen) => title(session, chosen, show, next: target);
      cards.draw();
    }

    show();
  }
}

web.HTMLImageElement picture(web.Element parent, Artwork art, Session session, int width, int height) {
  final image = add(parent, 'art', null, 'img') as web.HTMLImageElement;
  image.alt = '';
  image.onerror = ((web.Event _) => image.remove()).toJS;
  image.src = art.uriWithin(session.client, width: width, height: height).toString();
  return image;
}

class Cards {
  Cards(this.page, this.session, this.remote, this.rows, this.actions, {this.width = 1836, bool bind = true}) {
    viewport = add(page.root, 'viewport');
    track = add(viewport, 'track');
    var offset = 0;
    for (final row in rows) {
      tops.add(offset);
      offset += row.extent;
    }
    if (bind) {
      page.press = press;
      page.leave = dispose;
    }
  }

  final int width;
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
  final _rows = Window<_Line>();
  late final web.HTMLElement track;
  late Action onAction;
  late void Function(BaseItemDto) onTitle;
  Timer? _rest;
  int? _top;
  late int _bottom;

  void press(Key key) {
    if (key == Key.back) return page.back();
    if (key == Key.ok) {
      if (remote.row == 0) return onAction();
      return onTitle(rows[remote.row - 1].items[remote.column]);
    }
    if (key == Key.up && remote.row == 0) return page.upToMusic();
    if (remote.move(key)) draw(moving: true);
  }

  void draw({bool moving = false, bool select = true}) {
    final index = remote.row == 0 ? 0 : remote.row - 1;
    if (rows.isNotEmpty && index != _top) {
      _top = index;
      final top = tops[index];
      track.style.transform = 'translateY(-${top}px)';
      _bottom = top + (page.root.className == 'detail' ? 525 : 936);
      _rows.show(
        [if (index > 0) index - 1, for (var i = index; i < rows.length && tops[i] < _bottom; i++) i],
        (i) => _Line(track, rows[i], tops[i], remote.at(i + 1), width),
        (line) => line.remove(),
      );
    }
    if (remote.row == 0) {
      page.select(actions[remote.column]);
      if (page.root.className == 'home') {
        final button = actions[remote.column];
        final bar = button.parentElement!;
        if (button.offsetLeft < bar.scrollLeft) bar.scrollLeft = button.offsetLeft;
        if (button.offsetLeft + button.offsetWidth > bar.scrollLeft + bar.clientWidth) {
          bar.scrollLeft = button.offsetLeft + button.offsetWidth - bar.clientWidth;
        }
      }
    } else {
      final row = _rows[index];
      row.scroll(remote.column);
      if (select) page.select(row.cards[remote.column].root);
    }
    _rest?.cancel();
    if (moving) {
      _rest = Timer(const Duration(milliseconds: 160), _pictures);
    } else {
      _pictures();
    }
  }

  void _pictures() {
    for (final line in _rows.values) {
      if (line.top >= tops[_top!] && line.top + 67 < _bottom) line.load(session);
    }
  }
}

class _Line {
  _Line(web.Element parent, this.titles, this.top, int focus, this.extent) : root = add(parent, 'row') {
    root.style.top = '${top}px';
    add(root, 'row-title', titles.name);
    track = add(root, 'track');
    scroll(focus);
  }

  final web.HTMLElement root;
  final Titles titles;
  final int top;
  final int extent;
  late final web.HTMLElement track;
  final cards = Window<_Card>();
  Strip? _strip;

  void scroll(int focus) {
    final step = titles.width + 27;
    final strip = Strip(count: titles.items.length, step: step, extent: extent, focus: focus);
    if (_strip?.first == strip.first) return;
    _strip = strip;
    track.style.transform = 'translateX(-${strip.offset}px)';
    cards.show(strip.kept, (i) => _Card(track, titles, titles.items[i], i, step), (card) => card.remove());
  }

  void load(Session session) {
    final strip = _strip!;
    for (var i = strip.first; i < strip.end; i++) {
      cards[i].load(session);
    }
  }

  void remove() {
    cards.clear((card) => card.remove());
    root.remove();
  }
}

class _Card {
  _Card(web.Element parent, this.titles, this.item, this.index, int step, {int? columns}) : root = add(parent, 'card') {
    root.style.left = '${step * (columns == null ? index : index % columns)}px';
    root.style.width = '${titles.width}px';
    frame = add(root, 'frame');
    frame.style.height = '${titles.height}px';
    add(frame, 'placeholder', titles.label(item));
    if (item.progress case final double progress) {
      add(add(frame, 'progress'), 'done').style.width = '${progress * 100}%';
    }
    add(root, 'caption', titles.label(item));
    final note = item.episodeCode ?? item.productionYear?.toString();
    if (note != null) add(root, 'note', note);
  }

  final Titles titles;
  final BaseItemDto item;
  final int index;
  final web.HTMLElement root;
  late final web.HTMLElement frame;
  web.HTMLImageElement? _image;

  void load(Session session) {
    if (_image != null) return;
    final art = titles.wide ? (titles.seriesArt ? item.seriesWide : item.wide) : item.poster ?? item.wide;
    if (art != null) _image = picture(frame, art, session, titles.width, titles.height);
  }

  void remove() {
    _image?.removeAttribute('src');
    root.remove();
  }
}
