part of 'pages.dart';

bool canBrowse(BaseItemDto view) =>
    view.id != null &&
    switch (view.collectionType) {
      CollectionType.movies ||
      CollectionType.tvshows ||
      CollectionType.music ||
      CollectionType.homevideos ||
      CollectionType.unknown ||
      null => true,
      _ => false,
    };

FilterChoices _watchFilter(bool unseen) =>
    unseen ? const FilterChoices().toggle(FilterGroup.status, FilterChoice.unplayed.name) : const FilterChoices();

extension Libraries on App {
  void libraryPage(
    Session session,
    BaseItemDto view,
    Action back, {
    BaseItemDto? artist,
    ItemQuery? query,
    MusicKind initial = MusicKind.albums,
  }) {
    final music = view.collectionType == CollectionType.music || artist != null;
    final space = widthOf('canvas') - 2 * size('gutter') + size('cardGap');
    final format = Titles('', [], square: music);
    final grid = LibraryGrid(columns: space ~/ (format.width + size('cardGap')), rows: music ? 3 : 2);
    var kind = initial;
    if (music) grid.tool = [MusicKind.albums, MusicKind.artists, MusicKind.playlists].indexOf(kind);
    final inside = query ?? ItemQuery.inside(view);
    final base = inside.kinds.isEmpty
        ? ItemQuery(parentId: view.id, kinds: const [BaseItemKind.movie, BaseItemKind.series, BaseItemKind.video])
        : inside;
    final section = switch (view.collectionType) {
      CollectionType.movies => LibrarySection.films,
      CollectionType.tvshows => LibrarySection.series,
      _ => LibrarySection.mixed,
    };
    final settings = music || query != null
        ? null
        : ListSettings(profile: session.profile, preferences: session.preferences, name: section.settingsNameFor(view));
    final saved = settings?.restore(base);
    var recent = saved?.sort == ItemSort.added;
    var unseen = saved?.choices.has(FilterChoice.unplayed) ?? false;
    String? prefix;
    late PagedList<BaseItemDto> list;
    late Future<int> Function(String) findLetter;
    var played = session.played;
    late Action openList;
    void show() {
      final page = open('library', back);
      if (music) page.root.classList.add('music');
      final bar = add(page.root, 'tools');
      add(bar, 'name type-label', artist?.name ?? view.name);
      final buttons = <web.HTMLElement>[];
      final actions = <Action>[];
      final rail = add(page.root, 'alphabet');
      final letters = [for (final letter in LibraryGrid.alphabet.split('')) add(rail, 'letter', letter)];
      final track = add(add(page.root, 'grid'), 'track');
      final note = add(page.root, 'empty');
      final count = add(bar, 'count type-small');
      final cards = Window<_Card>();
      Timer? rest;
      final height = format.height + size('labelHeight') + size('gridGap');
      final columns = grid.columns;

      void pictures() {
        for (var i = grid.start; i < grid.end; i++) {
          if (list[i] != null) cards[i].load(session);
        }
      }

      void waitForRest() {
        rest?.cancel();
        rest = Timer(delay('focusDuration'), pictures);
      }

      void draw() {
        grid.total = list.total ?? 0;
        if (grid.index >= grid.total && list.total != null && grid.part != GridPart.letters) grid.jump(grid.index);
        count.textContent = grid.total == 0 ? '' : plural('items', grid.total);
        rail.concealed = grid.part != GridPart.letters;
        final missing = list[grid.index] == null;
        note.textContent = !missing
            ? ''
            : list.failure != null
            ? '${problem(list.failure!)}   ·   ${t('try_again')}'
            : list.total == 0
            ? t('library_empty')
            : '…';
        track.style.transform = 'translateY(-${height * grid.first}px)';
        cards.show(grid.kept.where((i) => list[i] != null), (i) {
          final card = _Card(session, track, format, list[i]!, i, space / columns, columns: columns);
          card.root.style.top = '${height * (i ~/ columns)}px';
          return card;
        }, (card) => card.remove());
        page.select(switch (grid.part) {
          GridPart.tools => buttons[grid.tool],
          GridPart.letters => letters[grid.letter],
          GridPart.covers => missing ? note : cards[grid.index].root,
        });
        if (rest?.isActive != true) pictures();
        if (missing && list.failure == null) unawaited(list.ensure(grid.index));
      }

      void visit() {
        unawaited(list.visit(grid.index));
        draw();
      }

      void reset() {
        grid.index = 0;
        grid.part = GridPart.covers;
        openList();
      }

      void button(String label, Action action, {bool on = false, String? icon, bool symbol = false}) {
        final button = add(bar, on ? 'button on' : 'button');
        if (icon != null) add(button, 'glyph $icon');
        button.appendChild(web.Text(label));
        if (symbol) button.classList.add('symbol');
        buttons.add(button);
        actions.add(action);
      }

      if (music && artist == null) {
        void tab(MusicKind tab, String label) => button(label, () {
          kind = tab;
          reset();
        }, on: kind == tab);
        tab(MusicKind.albums, t('albums'));
        tab(MusicKind.artists, t('artists'));
        tab(MusicKind.playlists, t('playlists'));
      } else if (!music && query == null) {
        void order(bool newest, String label) => button(
          label,
          () {
            recent = newest;
            settings!.saveOrder(base.copyWith(sort: recent ? ItemSort.added : ItemSort.name));
            prefix = null;
            reset();
          },
          on: recent == newest,
          icon: newest ? 'descending' : 'ascending',
        );
        order(false, "${t('sort')}: ${t('sort_name')}");
        order(true, t('sort_added'));
        button(
          t('filter_is_unplayed'),
          () {
            unseen = !unseen;
            settings!.saveChoices(base.copyWith(choices: _watchFilter(unseen)));
            reset();
          },
          on: unseen,
          icon: 'filter',
        );
      }
      button(prefix ?? t('letters'), () {
        grid.part = GridPart.letters;
        draw();
      }, on: prefix != null);
      if (artist == null && query == null)
        button(t('search'), () => searchPage(session, show, view: view), icon: 'search', symbol: true);

      bar.appendChild(count);
      page.hold = () {
        final item = list[grid.index];
        if (item != null) itemMenu(session, item, show);
      };
      final stop = list.revision.listen((_) {
        if (cards.values.any((card) => !identical(list[card.index], card.item))) {
          cards.clear((card) => card.remove());
        }
        draw();
      });
      page.leave = () {
        stop();
        rest?.cancel();
        cards.clear((card) => card.remove());
      };
      var turn = 0;
      page.press = (key) async {
        final request = ++turn;
        if (key == Key.back && grid.part != GridPart.letters) return back();
        if (key == Key.up && grid.part == GridPart.tools) return page.upToMusic();
        if (key == Key.ok) {
          switch (grid.part) {
            case GridPart.tools:
              return actions[grid.tool]();
            case GridPart.covers:
              final item = list[grid.index];
              if (item == null) return visit();
              if (item.type == BaseItemKind.musicArtist) return libraryPage(session, view, show, artist: item);
              return title(session, item, show);
            case GridPart.letters:
              final letter = LibraryGrid.alphabet[grid.letter];
              if (recent) {
                prefix = prefix == letter ? null : letter;
                return reset();
              }
              try {
                final to = await findLetter(letter);
                if (!page.active || turn != request) return;
                grid.jump(to);
                waitForRest();
                visit();
              } on Exception catch (error) {
                if (page.active && turn == request) note.textContent = problem(error);
              }
              return;
          }
        }
        final before = grid.index;
        grid.move(key, buttons.length);
        if (before != grid.index) {
          waitForRest();
          visit();
        } else {
          draw();
        }
      };
      if (played != session.played) {
        played = session.played;
        list.refresh(firstOnly: true);
      }
      waitForRest();
      visit();
    }

    openList = () {
      if (music) {
        final query = MusicQuery(
          kind,
          parentId: kind == MusicKind.playlists || artist != null ? null : view.id,
          artistId: artist?.id,
        );
        list = session.music.list(query);
        findLetter = (letter) => session.music.findLetter(query, letter);
      } else {
        final query = base.copyWith(
          sort: recent ? ItemSort.added : ItemSort.name,
          choices: _watchFilter(unseen),
          startsWith: () => prefix,
        );
        list = session.library.list(query);
        findLetter = (letter) => session.library.findLetter(query, letter);
      }
      show();
    };

    openList();
  }
}
