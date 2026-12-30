part of 'pages.dart';

class Titles {
  Titles(this.name, this.items, {this.wide = false, this.seriesArt = false});

  final String name;
  final List<BaseItemDto> items;
  final bool wide;
  final bool seriesArt;
  int get width => wide ? 393 : 219;
  int get height => wide ? 221 : 329;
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

extension Catalogue on App {
  List<Place> placesOf(Session session) => [
    (name: session.account.userName, open: people),
    (name: t('settings'), open: (back) => settings(session, back)),
  ];

  void home(Session session) {
    load(session.loadHome, (shelves) {
      final rows = <Titles>[];
      for (final shelf in shelves) {
        final items = shelf.items.value?.where(platform.canOpen).toList();
        if (items == null || items.isEmpty) continue;
        rows.add(
          Titles(
            heading(shelf),
            items,
            wide: shelf.isWatching,
            seriesArt: shelf.isWatching && !session.profile.showsEpisodePictures.value,
          ),
        );
      }
      final places = placesOf(session);
      final remote = Remote([places.length, for (final row in rows) row.items.length], row: rows.isEmpty ? 0 : 1);
      void show() {
        final page = open('home', askExit);
        logo(page.root);
        final bar = add(page.root, 'bar');
        final buttons = [for (final place in places) add(bar, 'button', place.name)];
        if (rows.isEmpty) add(page.root, 'empty', t('library_empty'));
        final cards = Cards(page, session, remote, rows, buttons);
        cards.onAction = () => places[remote.column].open(show);
        cards.onTitle = (item) => title(session, item, show);
        cards.draw();
        if (const String.fromEnvironment('MEASURE') != '') _mark('home');
      }

      show();
    }, () => people(askExit));
  }

  void title(Session session, BaseItemDto item, Action back, {BaseItemDto? next}) {
    if (item.type == BaseItemKind.season) {
      load(() => session.details.loadSeason(item), (answer) {
        final items = answer.episodes.where(platform.canOpen).toList();
        final place = items.indexWhere((episode) => episode.id == next?.id);
        final row = Titles(t('episodes'), items, wide: true);
        detail(session, answer.season, back, related: row, initial: place);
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
        final next = details.nextUp;
        detail(
          session,
          details.item,
          back,
          target: details.item.isHolder ? next : details.version,
          related: seasons.isEmpty ? null : Titles(t('seasons'), seasons),
          initial: next == null ? 0 : findSeason(seasons, next),
        );
      },
      back,
    );
  }

  void detail(Session session, BaseItemDto item, Action back, {BaseItemDto? target, Titles? related, int initial = 0}) {
    final rows = [if (related != null && related.items.isNotEmpty) related];
    final canPlay = target != null && target.canPlay && session.profile.canPlayMedia;
    final remote = Remote([1, for (final row in rows) row.items.length]);
    if (rows.isNotEmpty) {
      remote.remember(1, initial);
      if (!canPlay) remote.row = 1;
    }
    void show() {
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
      final cards = Cards(page, session, remote, rows, [button]);
      cards.onAction = () {
        if (!canPlay) return back();
        watch(session, target, () => title(session, item, back));
      };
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
  Cards(this.page, this.session, this.remote, this.rows, this.actions) {
    final viewport = add(page.root, 'viewport');
    track = add(viewport, 'track');
    var offset = 0;
    for (final row in rows) {
      tops.add(offset);
      offset += row.extent;
    }
    page.press = press;
    page.leave = () {
      _rest?.cancel();
      _rows.clear((line) => line.remove());
    };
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
    if (remote.move(key)) draw(moving: true);
  }

  void draw({bool moving = false}) {
    final index = remote.row == 0 ? 0 : remote.row - 1;
    if (rows.isNotEmpty && index != _top) {
      _top = index;
      final top = tops[index];
      track.style.transform = 'translateY(-${top}px)';
      _bottom = top + (page.root.className == 'home' ? 936 : 525);
      _rows.show(
        [if (index > 0) index - 1, for (var i = index; i < rows.length && tops[i] < _bottom; i++) i],
        (i) => _Line(track, rows[i], tops[i], remote.at(i + 1)),
        (line) => line.remove(),
      );
    }
    if (remote.row == 0) {
      page.select(actions[remote.column]);
    } else {
      final row = _rows[index];
      row.scroll(remote.column);
      page.select(row.cards[remote.column].root);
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
  _Line(web.Element parent, this.titles, this.top, int focus) : root = add(parent, 'row') {
    root.style.top = '${top}px';
    add(root, 'row-title', titles.name);
    track = add(root, 'track');
    scroll(focus);
  }

  final web.HTMLElement root;
  final Titles titles;
  final int top;
  late final web.HTMLElement track;
  final cards = Window<_Card>();
  Strip? _strip;

  void scroll(int focus) {
    final step = titles.width + 27;
    final strip = Strip(count: titles.items.length, step: step, extent: 1836, focus: focus);
    if (_strip?.first == strip.first) return;
    _strip = strip;
    track.style.transform = 'translateX(-${strip.offset}px)';
    cards.show(strip.kept, (i) => _Card(track, titles, i, step), (card) => card.remove());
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
  _Card(web.Element parent, this.titles, int index, int step) : item = titles.items[index], root = add(parent, 'card') {
    root.style.left = '${step * index}px';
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
