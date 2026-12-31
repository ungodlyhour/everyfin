part of 'pages.dart';

extension CollectionPage on App {
  void collection(Session session, BaseItemDto item, Action back, {int? index, int group = 0}) {
    final collections = Collections(client: session.client, library: session.library);
    load(() => (session.library.getItem(item.id!), collections.getContents(item.id!)).wait, (answer) {
      final (collection, contents) = answer;
      final list = contents.list;
      final first = list?[0] ?? contents.groups.firstOrNull?.items.firstOrNull;
      final page = open('detail', back);
      final backdrop = Backdrop(page, session)..show(collection.backdrop ?? first?.backdrop);
      final face = add(page.root, 'corner');
      avatar(face, session, session.account);
      final hero = add(page.root, 'hero collection-head');
      final copy = add(hero, 'copy');
      _heading(copy, session, collection, collection, null);
      if ((collection.overview ?? '').isEmpty) copy.querySelector('.overview')!.textContent = t('about_more');
      final actions = add(hero, 'actions');
      final buttons = <web.HTMLElement>[];
      final commands = <Action>[];
      void resume([int? at]) => this.collection(session, collection, back, index: at);
      void button(String icon, String label, Action action) {
        final button = add(actions, 'button $icon');
        add(button, 'glyph $icon');
        button.appendChild(web.Text(label));
        buttons.add(button);
        commands.add(action);
      }

      final playable = !contents.isEmpty && session.profile.canPlayMedia;
      if (playable) {
        button('play', t('play'), () => playList(session, collection, resume));
        button('shuffle', t('shuffle'), () => playList(session, collection, resume, shuffle: true));
      }
      if (!contents.isEmpty && collection.canMarkPlayed) {
        button(
          collection.isPlayed ? 'watched' : 'check',
          t('watched'),
          () => load(
            () => session.library.setPlayed(collection.id!, isPlayed: !collection.isPlayed),
            (_) => resume(),
            resume,
          ),
        );
      }
      button(
        collection.isFavorite ? 'favorite' : 'favoriteBorder',
        t('favorite'),
        () => load(
          () => session.library.setFavorite(collection.id!, isFavorite: !collection.isFavorite),
          (_) => resume(),
          resume,
        ),
      );
      button('more', t('more'), () => itemMenu(session, collection, resume));
      if (list != null && !contents.isEmpty) {
        _collectionGrid(page, session, hero, face, list, buttons, commands, backdrop, resume, index);
        return;
      }
      final rows = [
        for (final group in contents.groups)
          Titles(
            group.kind == null ? t('other') : describeKind(group.kind!),
            group.items,
            square: group.kind == BaseItemKind.musicAlbum,
            wide: group.kind == BaseItemKind.episode || group.kind == BaseItemKind.video,
          ),
      ];
      final remote = Remote([
        buttons.length,
        for (final row in rows) row.items.length,
      ], row: group.clamp(0, rows.length));
      if (index != null) remote.remember(remote.row, index);
      void again() => this.collection(session, collection, back, index: remote.column, group: remote.row);
      final cards = Cards(page, session, remote, rows, buttons);
      cards.track.appendChild(hero);
      if (rows.isEmpty) add(cards.track, 'row-title type-heading', t('nothing_in_it'));
      cards.onAction = () => commands[remote.column]();
      cards.onTitle = (entry) => title(session, entry, again);
      cards.onHold = (entry) => itemMenu(session, entry, again);
      page.leave = () {
        cards.dispose();
        backdrop.dispose();
      };
      cards.draw();
    }, back);
  }

  void _collectionGrid(
    Page page,
    Session session,
    web.Element hero,
    web.HTMLElement face,
    PagedList<BaseItemDto> list,
    List<web.HTMLElement> buttons,
    List<Action> commands,
    Backdrop backdrop,
    void Function([int?]) resume,
    int? index,
  ) {
    final track = add(add(page.root, 'viewport'), 'track collection');
    track.appendChild(hero);
    final format = Titles(
      '',
      [],
      square: list[0]?.isMusic == true,
      wide: list[0]?.type == BaseItemKind.episode || list[0]?.type == BaseItemKind.video,
    );
    final space = widthOf('canvas') - 2 * size('gutter') + size('cardGap');
    final height = format.height + size('labelHeight') + size('gridGap');
    final grid = LibraryGrid(columns: space ~/ (format.width + size('cardGap')))
      ..total = list.total ?? 0
      ..part = index == null ? GridPart.tools : GridPart.covers
      ..index = (index ?? 0).clamp(0, (list.total ?? 1) - 1);
    final cards = Window<_Card>();
    final note = add(track, 'type-label');
    void draw() {
      grid.total = list.total ?? 0;
      final top = grid.part == GridPart.tools;
      face.concealed = !top;
      final inset = top ? size('detailHeight') + size('buttonsHeight') + size('detailSpace') : size('peek');
      track.style.transform = 'translateY(${inset - grid.first * height}px)';
      cards.show(grid.kept.where((i) => list[i] != null), (i) {
        final card = _Card(session, track, format, list[i]!, i, space / grid.columns, columns: grid.columns);
        card.root.style.top = '${size('gridTop') + height * (i ~/ grid.columns)}px';
        return card;
      }, (card) => card.remove());
      for (final i in grid.inSight(grid.first * height, height, heightOf('canvas') - inset - size('gridTop'))) {
        if (cards.has(i)) cards[i].load(session);
      }
      note.textContent = list.failure == null ? '' : t('try_again');
      page.select(
        top
            ? buttons[grid.tool]
            : cards.has(grid.index)
            ? cards[grid.index].root
            : note,
      );
    }

    final stop = list.revision.listen((_) => draw());
    void again() => resume(grid.index);
    page.hold = () {
      if (list[grid.index] case final entry?) itemMenu(session, entry, again);
    };
    page.press = (key) {
      if (key == Key.back) return page.back();
      if (key == Key.ok) {
        if (grid.part == GridPart.tools) return commands[grid.tool]();
        final entry = list[grid.index];
        if (entry == null) {
          unawaited(list.retry(grid.index));
          return;
        }
        return title(session, entry, again);
      }
      grid.move(key, buttons.length);
      if (grid.part == GridPart.letters) grid.part = GridPart.covers;
      unawaited(list.visit(grid.index));
      draw();
    };
    page.control = (request) {
      if (request case ControlPress(button: ControlButton.play || ControlButton.playPause)) {
        if (grid.part == GridPart.tools && session.profile.canPlayMedia) return commands.first();
        if (list[grid.index] case final entry?) playCard(session, entry, again);
      }
    };
    page.leave = () {
      stop();
      cards.clear((c) => c.remove());
      backdrop.dispose();
    };
    draw();
    unawaited(list.visit(grid.index));
  }

  void playList(
    Session session,
    BaseItemDto item,
    Action back, {
    bool shuffle = false,
    int index = 0,
    BaseItemDto? entry,
  }) {
    if (shuffle && item.type == BaseItemKind.playlist && item.isHeard) {
      if (!session.profile.canPlayMedia) return;
      final strip = music ??= MusicStrip(this, session);
      unawaited(strip.shuffle(item));
      return;
    }
    final lineups = Lineups(client: session.client, library: session.library);
    load(
      () => shuffle
          ? lineups.shuffled(item)
          : entry == null
          ? lineups.of(item)
          : lineups.inPlaylist(item.id!, index: index, entry: entry),
      (lineup) {
        if (lineup.items.isEmpty) _news.add(t('nothing_to_play'));
        if (lineup.items.isEmpty || !session.profile.canPlayMedia) return back();
        final items = lineup.items;
        if (items[lineup.start].isSong) {
          back();
          final strip = music ??= MusicStrip(this, session);
          unawaited(session.listening.playAll(items, start: lineup.start));
          return strip.open();
        }
        watchAll(session, lineup, () {
          session.watched();
          back();
        }, shuffle: shuffle);
      },
      back,
    );
  }
}
