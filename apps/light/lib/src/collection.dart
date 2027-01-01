part of 'pages.dart';

extension CollectionPage on App {
  void collection(Session session, BaseItemDto item, Action back, {int? index, int group = 0, _DetailOutside? known}) {
    final collections = session.collections;
    final canManage = session.profile.canManageCollections;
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
      final around = known ?? _DetailOutside(this, session, collection);
      void resume([int? at]) => this.collection(session, collection, back, index: at, known: around);
      void change(Future<void> Function() work) =>
          unawaited(_attempt(page, work).then((worked) => worked ? resume() : null));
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
          () => change(() => session.library.setPlayed(collection.id!, isPlayed: !collection.isPlayed)),
        );
      }
      button(
        collection.isFavorite ? 'favorite' : 'favoriteBorder',
        t('favorite'),
        () => change(() => session.library.setFavorite(collection.id!, isFavorite: !collection.isFavorite)),
      );
      if (hasItemMenu(session, collection)) {
        button('more', t('more'), () => itemMenu(session, collection, resume, pageId: collection.id));
      }
      List<MenuChoice> choicesFor(BaseItemDto entry, Action again) => [
        if (canManage && !entry.isOutside)
          (
            icon: 'close',
            label: t('remove_from_collection'),
            choose: () => unawaited(_alter(page, () => collections.remove(collection.id!, [entry.id!]), again)),
          ),
      ];

      if (list != null && !contents.isEmpty) {
        _collectionGrid(
          page,
          session,
          hero,
          face,
          list,
          buttons,
          commands,
          backdrop,
          resume,
          index,
          around,
          choicesFor,
        );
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
        ?around.missingRow,
      ];
      final remote = Remote([
        buttons.length,
        for (final row in rows) row.items.length,
      ], row: group.clamp(0, rows.length));
      if (index != null) remote.remember(remote.row, index);
      void again() =>
          this.collection(session, collection, back, index: remote.column, group: remote.row, known: around);
      final above = contents.isEmpty ? size('emptyCollection') : 0;
      final cards = Cards(page, session, remote, rows, buttons, above: above);
      cards.track.appendChild(hero);
      if (contents.isEmpty) {
        add(cards.track, 'row-title type-heading', canManage ? t('collection_empty') : t('nothing_in_it'));
      }
      cards.onAction = () => commands[remote.column]();
      cards.onTitle = (entry) => title(session, entry, again);
      cards.onHold = (entry) => itemMenu(session, entry, again, special: choicesFor(entry, again));
      void update() {
        face.concealed = remote.row != 0;
        around.look();
      }

      page.press = (key) {
        cards.press(key);
        if (page.active) update();
      };
      page.leave = () {
        around.close();
        cards.dispose();
        backdrop.dispose();
      };
      cards.draw();
      around
        ..open(page, () => cards)
        ..ready();
      update();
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
    _DetailOutside around,
    List<MenuChoice> Function(BaseItemDto entry, Action again) choicesFor,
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
    final below = _BelowGrid(page, session, track, around);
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
      below.show(size('gridTop') + height * grid.rowCount, isNear: grid.first + grid.rows >= grid.rowCount);
    }

    final stop = list.revision.listen((_) => draw());
    void again() => resume(grid.index);
    page.hold = () {
      if (below.selected case final missing?) return itemMenu(session, missing, again);
      if (list[grid.index] case final entry?) {
        itemMenu(session, entry, again, special: choicesFor(entry, again));
      }
    };
    page.press = (key) {
      if (key == Key.back) return page.back();
      if (below.selected case final missing? when key == Key.ok) return title(session, missing, again);
      if (below.move(key, isLast: grid.part == GridPart.covers && grid.row + 1 == grid.rowCount)) return draw();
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
      below.look();
    };
    page.control = (request) {
      if (request.isPlay) {
        if (below.selected case final missing?) return playCard(session, missing, again);
        if (grid.part == GridPart.tools && session.profile.canPlayMedia) return commands.first();
        if (list[grid.index] case final entry?) playCard(session, entry, again);
      }
    };
    page.leave = () {
      stop();
      below.close();
      cards.clear((c) => c.remove());
      backdrop.dispose();
    };
    draw();
    below.open(draw, isDown: () => grid.part == GridPart.covers);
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
      describe: _explain,
    );
  }
}
