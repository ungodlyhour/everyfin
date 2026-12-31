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

  void appearance([int at = 0]) {
    void apply(int index) {
      if (index == 0) {
        wide = !wide;
        settings?.isWide = wide;
      } else {
        titles = !titles;
        settings?.hasTitles.value = titles;
      }
      grid = layout()
        ..follow(grid)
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
