part of 'pages.dart';

typedef _AddTool = void Function(String label, Action run, {bool on, String? icon, bool symbol});

extension _LibraryTools on _LibraryList {
  void addTools(_AddTool button, {required bool playable, required bool surprise}) {
    if (music) {
      if (artist == null) {
        void tab(MusicKind tab, String label) => button(label, () {
          kind = tab;
          grid.jump(0);
          grid.part = GridPart.covers;
          open();
        }, on: kind == tab);
        tab(MusicKind.albums, t('albums'));
        tab(MusicKind.artists, t('artists'));
        tab(MusicKind.playlists, t('playlists'));
      } else {
        button(t('back'), back);
      }
    } else {
      if (query.sorts.length > 1) {
        final icon = query.sort == ItemSort.random
            ? 'sort'
            : query.direction == SortOrder.ascending
            ? 'ascending'
            : 'descending';
        button(sortLabel(query.sort), sort, icon: icon);
      }
      if (query.filterGroups.isNotEmpty) {
        button(filterLabel(query.choices.count), filter, icon: 'filter', on: !query.choices.isEmpty);
      }
      button(t('view'), appearance, icon: 'look', symbol: true);
      if (playable) {
        button(t('play_all'), () => play(false), icon: 'play', symbol: true);
        button(t('shuffle'), () => play(true), icon: 'shuffle', symbol: true);
      }
      if (surprise) button(t('surprise_me'), pick, icon: 'surprise', symbol: true);
    }
    if (artist == null && !nested)
      button(t('search'), () => app.searchPage(session, show, view: view), icon: 'search', symbol: true);
  }

  void sort() {
    final sorts = query.sorts;
    menu.show(t('sort'), [
      for (final choice in sorts)
        (
          name: describeSort(choice),
          on: choice == query.sort,
          choose: () {
            final next = query.sortedBy(choice);
            settings?.saveOrder(next);
            change(next);
          },
        ),
    ], detail: (i) => sorts[i] == query.sort && query.sort != ItemSort.random ? t('sort_turn') : null);
  }

  void reset() {
    final next = query.copyWith(choices: const FilterChoices(), startsWith: () => null);
    settings?.saveChoices(next);
    change(next);
  }

  void filter([int at = 0]) {
    final groups = query.filterGroups;
    menu.show(
      t('filter'),
      [
        for (final (i, group) in groups.indexed)
          (name: describeGroup(group), on: false, choose: () => groupMenu(group, i)),
        if (!query.choices.isEmpty)
          (
            name: t('filter_reset'),
            on: false,
            choose: () {
              reset();
              filter();
            },
          ),
      ],
      focus: at,
      detail: (i) => i < groups.length ? describeFilters(groups[i], query.choices) : null,
    );
  }

  Future<void> groupMenu(FilterGroup group, int index) async {
    final title = describeGroup(group);
    final before = query.choices;
    var chosen = before;
    void done() {
      if (before != chosen) {
        final next = query.copyWith(choices: chosen);
        settings?.saveChoices(next);
        change(next);
      }
      filter(index);
    }

    final List<FilterOption> options;
    if (group.isFromServer) {
      menu.show(title, [(name: '…', on: false, choose: done)], onBack: done);
      final waiting = menu.root;
      try {
        options = await filters.get(group);
      } on Exception catch (error) {
        if (page.active && menu.root == waiting) {
          menu.show(title, [
            (name: '${problem(error)}   ·   ${t('try_again')}', on: false, choose: () => groupMenu(group, index)),
          ], onBack: done);
        }
        return;
      }
      if (!page.active || menu.root != waiting) return;
    } else {
      options = [for (final choice in FilterChoice.of(group)) (value: choice.name, label: describeChoice(choice))];
    }
    void showGroup(int at) {
      menu.show(
        title,
        [
          for (final (i, option) in options.indexed)
            (
              name: option.label,
              on: chosen[group].contains(option.value),
              choose: () {
                chosen = chosen.toggle(group, option.value);
                showGroup(i);
              },
            ),
          if (options.isEmpty) (name: t('filter_nothing'), on: false, choose: done),
        ],
        focus: at,
        onBack: done,
      );
    }

    showGroup(0);
  }

  void appearance([int at = 0]) {
    void apply(int index) {
      if (index == 0) {
        wide = !wide;
        settings?.isWide = wide;
      } else {
        titles = !titles;
        settings?.hasTitles.value = titles;
      }
      final previous = grid;
      grid = layout()
        ..index = previous.index
        ..tool = previous.tool
        ..part = GridPart.tools;
      show();
      appearance(index);
    }

    menu.show(
      t('view'),
      [
        (name: t('view_wide'), on: false, choose: () => apply(0)),
        (name: t('view_titles'), on: false, choose: () => apply(1)),
      ],
      focus: at,
      detail: (i) => (i == 0 ? wide : titles) ? t('on') : t('off'),
    );
  }

  Future<void> gather<T>(Future<T> Function() ask, void Function(T) ready) async {
    if (gathering) return;
    gathering = true;
    final here = page;
    final focus = page.focus;
    try {
      final result = await ask();
      if (here.active && !session.hidden && here.focus == focus) ready(result);
    } on Exception catch (error) {
      if (here.active) count.textContent = problem(error);
    } finally {
      gathering = false;
    }
  }

  void pick() => gather(() => session.library.getSurprise(query), (item) {
    if (item != null) app.title(session, item, show);
  });

  void play(bool shuffle) {
    final playable = query.playable!;
    gather(
      () => playable == query && !shuffle
          ? list.take(queueLimit)
          : session.library.getPlayable(shuffle ? playable.copyWith(sort: ItemSort.random) : playable),
      (items) {
        if (items.isEmpty) return;
        void watched() {
          session.watched();
          show();
        }

        app.watchAll(session, Lineup(items), watched, shuffle: shuffle);
      },
    );
  }
}
