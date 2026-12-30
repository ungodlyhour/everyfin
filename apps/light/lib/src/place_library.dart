part of 'pages.dart';

/// The tabs between the places and their contents. Down stops on the tools, OK skips them.
class _Sections {
  _Sections(this.page, List<String> labels, this.index, this.change, {required this.focused}) {
    final line = add(page.root, 'sub-bar');
    buttons = [for (final label in labels) add(line, 'button', label)];
    buttons[index].classList.add('current');
    if (focused) page.select(buttons[index]);
    page.enterContent = () {
      if (focused) press(Key.ok);
    };
  }

  final Page page;
  late final List<web.HTMLElement> buttons;
  final int index;
  late int at = index;
  final void Function(int index, bool preview) change;
  late void Function(bool tools) enter;
  bool focused;
  Timer? _pause;

  void dispose() => _pause?.cancel();

  void focus() {
    focused = true;
    at = index;
    page.select(buttons[at]);
  }

  void press(Key key) {
    _pause?.cancel();
    switch (key) {
      case Key.up:
        page.upToMusic();
      case Key.back:
        page.back();
      case Key.ok || Key.down:
        if (at != index) return change(at, false);
        focused = false;
        enter(key == Key.down);
      case Key.left || Key.right:
        at = (at + (key == Key.left ? -1 : 1)).clamp(0, buttons.length - 1);
        page.select(buttons[at]);
        if (at != index) _pause = Timer(delay('backdropDelay'), () => change(at, true));
    }
  }
}

extension PlaceLibrary on App {
  void placeLibrary(Session session, BaseItemDto view, Action back) {
    final sections = LibrarySection.of(view);
    final preferred = session.profile.custom(LibrarySection.startSettingFor(view)).value;
    final names = [
      for (final section in sections)
        switch (section) {
          LibrarySection.collections => t('collections'),
          LibrarySection.playlists => t('playlists'),
          LibrarySection.genres => t('genres'),
          LibrarySection.suggestions => t('suggestions'),
          LibrarySection.mixed => t('films_and_series'),
          LibrarySection.folders => t('folders'),
          _ => t('favorites'),
        },
    ];
    void show(int index, bool preview, [LibraryGrid? position]) {
      final section = sections[index];
      final settings = ListSettings(
        profile: session.profile,
        preferences: session.preferences,
        name: section.settingsNameFor(view),
      );
      final query = section.queryFor(view);
      final page = open('library', back);
      final tabs = _Sections(page, names, index, show, focused: preview);
      if (query != null) {
        _PlaceGrid(
          page,
          session,
          view,
          settings,
          settings.restore(query),
          tabs,
          (position) => show(index, false, position),
          position,
        );
      } else {
        final genres = section == LibrarySection.genres;
        final browse = session.library.browse;
        _libraryRows(page, session, tabs, genres ? browse.getGenres(view) : browse.getSuggestions(view));
      }
    }

    final initial = sections.indexWhere((s) => s.stored == preferred);
    show(initial < 0 ? 0 : initial, places!.preview || places!.down);
  }

  Future<void> _libraryRows(Page page, Session session, _Sections tabs, Future<List<Shelf>> shelves) async {
    void resume() => tabs.change(tabs.index, false);
    page.leave = tabs.dispose;
    page.press = (key) {
      if (tabs.focused) return tabs.press(key);
      if (key == Key.up) tabs.focus();
      if (key == Key.back) page.back();
    };
    tabs.enter = (_) => tabs.focus();
    final note = add(page.root, 'empty', '…');
    try {
      final all = await shelves;
      if (!page.active) return;
      final rows = <Titles>[];
      var next = 0;
      // There can be hundreds of genres, each needing its own request.
      Future<void> more() async {
        final batch = all.any((s) => s.isLazy) ? 3 : all.length;
        final before = rows.length;
        while (next < all.length && rows.length == before && page.active) {
          final group = all.skip(next).take(batch);
          await Future.wait(group.map((s) => s.ensure()));
          for (final shelf in group) {
            final items = shelf.items.value;
            if (items == null || items.isEmpty) continue;
            rows.add(
              Titles(
                heading(shelf),
                [...items, if (shelf.all != null && shelf.hasMore) BaseItemDto.of(name: t('show_all'))],
                id: shelf.id,
                wide: shelf.isWatching,
              ),
            );
          }
          next += batch;
        }
      }

      await more();
      if (!page.active) return;
      if (rows.isEmpty) {
        final error = all.map((s) => s.failure.value).nonNulls.firstOrNull;
        if (error != null) throw error;
        note.textContent = t('library_empty');
        tabs.focus();
        return;
      }
      note.remove();
      page.root.classList.add('suggestions');
      var loading = false;
      Cards? cards;
      void display() {
        final last = cards?.remote;
        cards?.dispose();
        final remote = Remote([1, for (final row in rows) row.items.length], row: last?.row ?? 1);
        if (last != null) {
          for (var i = 1; i < last.lengths.length; i++) {
            remote.remember(i, last.at(i));
          }
        }
        final shown = cards = Cards(page, session, remote, [...rows], [], bind: false);
        shown.onTitle = (item) {
          if (item.id != null) return title(session, item, resume);
          final row = rows[remote.row - 1];
          final query = all.firstWhere((s) => s.id == row.id).all!;
          libraryPage(session, BaseItemDto.of(name: row.name), resume, query: query);
        };
        page.hold = () {
          if (shown.selected.id != null) itemMenu(session, shown.selected, resume);
        };
        tabs.enter = (_) => shown.draw();
        page.press = (key) async {
          if (tabs.focused) return tabs.press(key);
          if (key == Key.up && remote.row == 1) return tabs.focus();
          final end = remote.lengths.length - 1;
          final waiting = key == Key.down && remote.row == end;
          shown.press(key);
          if (key != Key.down || remote.row < end - 1 || loading || next >= all.length) return;
          loading = true;
          await more();
          loading = false;
          if (!page.active) return;
          if (waiting && remote.row == end && rows.length > end && !tabs.focused) remote.row++;
          display();
        };
        shown.draw(select: !tabs.focused);
      }

      page.leave = () {
        tabs.dispose();
        cards?.dispose();
      };
      display();
    } on Exception catch (error) {
      if (page.active) {
        note.textContent = problem(error);
        tabs.focus();
        tabs.enter = (_) => resume();
      }
    }
  }
}

/// A section of a library. Keep the server's order and the place in it across visits to a title.
class _PlaceGrid {
  _PlaceGrid(
    this.page,
    this.session,
    this.view,
    this.settings,
    this.query,
    this.tabs,
    this.restore,
    LibraryGrid? position,
  ) {
    if (position != null) grid = position;
    _load();
    tabs.enter = (tools) {
      grid.part = tools ? GridPart.tools : GridPart.covers;
      _draw();
    };
    page
      ..press = _press
      ..hold = () {
        final item = list[grid.index];
        if (item != null) page.app.itemMenu(session, item, _resume);
      }
      ..leave = () {
        tabs.dispose();
        _stop();
        _rest?.cancel();
        _clear();
      };
  }

  final Page page;
  final Session session;
  final BaseItemDto view;
  final ListSettings settings;
  final _Sections tabs;
  final void Function(LibraryGrid) restore;
  ItemQuery query;
  late final format = Titles(
    '',
    [],
    square: query.kinds.contains(BaseItemKind.playlist),
    wide: settings.isWide == true,
  );
  late final space = widthOf('canvas') - 2 * size('gutter') + size('cardGap');
  late LibraryGrid grid = LibraryGrid(
    columns: space ~/ (format.width + size('cardGap')),
    rows: format.square || format.wide ? 3 : 2,
  );
  late final bar = add(page.root, 'tools');
  late final count = add(bar, 'count type-small');
  late final track = add(add(page.root, 'grid'), 'track');
  late final note = add(page.root, 'empty');
  late final rail = add(page.root, 'alphabet');
  late final letters = [for (final letter in LibraryGrid.alphabet.split('')) add(rail, 'letter', letter)];
  final cards = Window<_Card>();
  final tools = <({web.HTMLElement button, Action invoke})>[];
  late PagedList<BaseItemDto> list;
  Timer? _rest;
  Action _stop = () {};
  int _move = 0;

  void _clear() => cards.clear((c) => c.remove());

  void _load() {
    _stop();
    _clear();
    list = session.library.list(query);
    _stop = list.revision.listen((_) {
      if (cards.values.any((card) => !identical(list[card.index], card.item))) _clear();
      _draw();
    });
    _tools();
    _visit();
  }

  void _resume() {
    restore(grid);
  }

  void _tools() {
    bar.textContent = '';
    tools.clear();
    void tool(String icon, String label, Action invoke, {bool symbol = false}) {
      final button = add(bar, symbol ? 'button symbol' : 'button');
      add(button, 'glyph $icon');
      button.appendChild(web.Text(label));
      tools.add((button: button, invoke: invoke));
    }

    final direction = query.direction == SortOrder.ascending ? 'ascending' : 'descending';
    tool(query.sort == ItemSort.random ? 'sort' : direction, "${t('sort')}: ${_sortName(query.sort)}", _sort);
    tool('filter', query.choices.isEmpty ? t('filter') : t('filter_count', {'count': query.choices.count}), _filter);
    tool('look', t('view'), _view, symbol: true);
    if (query.playable case final playable? when session.profile.canPlayMedia) {
      tool('play', t('play'), () => page.app.playQuery(session, playable, _resume), symbol: true);
      tool(
        'shuffle',
        t('shuffle'),
        () => page.app.playQuery(session, playable.copyWith(sort: ItemSort.random), _resume),
        symbol: true,
      );
    }
    tool('search', t('search'), () => page.app.searchPage(session, _resume, view: view), symbol: true);
    bar.appendChild(count);
    grid.tool = grid.tool.clamp(0, tools.length - 1);
    page.root.classList.toggle('no-titles', !settings.hasTitles.value);
  }

  void _sort() {
    final form = _choices(page, t('sort'));
    form.page.root.classList.add('long-menu');
    for (final sort in query.sorts) {
      form.button(_sortName(sort), () {
        form.page.back();
        final reverse = query.direction == SortOrder.ascending ? SortOrder.descending : SortOrder.ascending;
        query = query.copyWith(sort: sort, order: sort == query.sort ? reverse : null);
        settings.saveOrder(query);
        grid.index = 0;
        _load();
      });
    }
    form.select(query.sorts.indexOf(query.sort));
  }

  void _filter() {
    final form = _choices(page, t('filter'));
    void change(FilterChoices choices) {
      form.page.back();
      query = query.copyWith(choices: choices);
      settings.saveChoices(query);
      grid.index = 0;
      _load();
    }

    for (final (choice, label) in [
      (FilterChoice.unplayed, t('filter_is_unplayed')),
      (FilterChoice.played, t('filter_is_played')),
      (FilterChoice.favorite, t('filter_is_favorite')),
    ]) {
      final button = form.button(label, () => change(query.choices.toggle(FilterGroup.status, choice.name)));
      if (query.choices.has(choice)) add(button, 'glyph check');
    }
    form.button(t('clear'), () => change(const FilterChoices()));
  }

  void _view() {
    final form = _choices(page, t('view'));
    if (!format.square)
      form.button(t('view_wide'), () {
        settings.isWide = !format.wide;
        tabs.change(tabs.index, false);
      });
    form.button(t('view_titles'), () {
      settings.hasTitles.value = !settings.hasTitles.value;
      form.page.back();
      _tools();
      _draw();
    });
  }

  void _pictures() {
    for (var i = grid.start; i < grid.end; i++) {
      if (cards.has(i)) cards[i].load(session);
    }
  }

  void _visit() {
    unawaited(list.visit(grid.index));
    _draw();
  }

  void _draw() {
    grid.total = list.total ?? 0;
    if (list.total == 0 && grid.part == GridPart.covers && list.failure == null) grid.part = GridPart.tools;
    if (grid.total > 0 && grid.index >= grid.total) grid.jump(grid.index);
    count.textContent = grid.total == 0 ? '' : plural('items', grid.total);
    final height = format.height + size('labelHeight') + size('gridGap');
    track.style.transform = 'translateY(-${height * grid.first}px)';
    cards.show(grid.kept.where((i) => list[i] != null), (i) {
      final item = list[i]!;
      final card = _Card(session, track, format, item, i, space / grid.columns, columns: grid.columns);
      card.root.style.top = '${height * (i ~/ grid.columns)}px';
      if (item.type == BaseItemKind.boxSet && item.poster == null) {
        final label = card.frame.querySelector('.placeholder')!;
        label.classList.add('missing-cover');
        add(label, 'glyph collection');
      }
      return card;
    }, (card) => card.remove());
    if (_rest?.isActive != true) _pictures();
    rail.concealed = grid.part != GridPart.letters;
    final failure = list.failure;
    note.textContent = cards.has(grid.index)
        ? ''
        : failure != null
        ? '${problem(failure)}   ·   ${t('try_again')}'
        : list.total == 0
        ? t('library_empty')
        : '…';
    if (!tabs.focused)
      page.select(switch (grid.part) {
        GridPart.tools => tools[grid.tool].button,
        GridPart.letters => letters[grid.letter],
        GridPart.covers => cards.has(grid.index) ? cards[grid.index].root : note,
      });
  }

  void _press(Key key) async {
    final turn = ++_move;
    if (tabs.focused) return tabs.press(key);
    if (key == Key.back && grid.part != GridPart.letters) return page.back();
    if (key == Key.up && grid.part == GridPart.tools) return tabs.focus();
    if (key == Key.ok) {
      switch (grid.part) {
        case GridPart.tools:
          return tools[grid.tool].invoke();
        case GridPart.covers:
          final item = list[grid.index];
          if (item == null) {
            if (list.failure != null) unawaited(list.retry(grid.index));
            return;
          }
          if (item.type == BaseItemKind.folder) return page.app.placeLibrary(session, item, _resume);
          return page.app.title(session, item, _resume);
        case GridPart.letters:
          final letter = LibraryGrid.alphabet[grid.letter];
          if (!query.isInNameOrder) {
            query = query.copyWith(startsWith: () => query.startsWith == letter ? null : letter);
            grid.jump(0);
            return _load();
          }
          try {
            final found = await session.library.findLetter(query, letter);
            if (turn != _move || !page.active) return;
            grid.jump(found);
            _visit();
          } on Exception catch (error) {
            if (turn == _move && page.active) note.textContent = problem(error);
          }
          return;
      }
    }
    final before = grid.index;
    grid.move(key, tools.length);
    if (grid.index == before) return _draw();
    _rest?.cancel();
    _rest = Timer(delay('focusDuration'), _pictures);
    _visit();
  }
}

String _sortName(ItemSort sort) => switch (sort) {
  ItemSort.name => t('sort_name'),
  ItemSort.added => t('sort_added'),
  ItemSort.released => t('sort_released'),
  ItemSort.played => t('sort_played'),
  ItemSort.plays => t('sort_plays'),
  ItemSort.random => t('sort_random'),
  ItemSort.rating => t('sort_rating'),
  ItemSort.ageRating => t('sort_age_rating'),
  ItemSort.episodeAdded => t('sort_episode_added'),
  ItemSort.critics => t('sort_critics'),
  ItemSort.number => t('sort_number'),
  ItemSort.runtime => t('sort_runtime'),
};

Menu _choices(Page source, String title, {Action? dismiss}) {
  final menu = Menu(_overlay(source, 'item-menu side'), title);
  if (dismiss != null) menu.page.press = (key) => key == Key.back ? dismiss() : menu._press(key);
  return menu;
}

Page _overlay(Page source, String name, {Action? onClose}) {
  final focus = source.focus;
  final root = add(source.root, name);
  final app = source.app;
  source.highlight(null);
  final overlay = app.current = Page(app, root, () {
    onClose?.call();
    root.remove();
    app.current = source;
    source.highlight(focus);
    if (source.root.classList.contains('live-tv')) source.onShow?.call();
    if (source.root.className == 'home') focus?.classList.add('enlarged');
  });
  overlay.leave = () {
    source.bar?.dispose();
    source.leave();
  };
  return overlay;
}
