part of 'pages.dart';

/// A music library: MusicView in the client.
class _MusicSections extends _TabbedPlace {
  _MusicSections(super.app, super.session, super.view, super.back);

  @override
  late final tabs = [for (final MapEntry(key: id, value: label) in describeMusicTabs().entries) (id: id, label: label)];

  @override
  void open() {
    final kind = musicTabs[tabs[index].id];
    if (kind == null) {
      return _LibraryShelves(this, ask: _suggest, describeEmpty: () => t('library_empty'), dress: _name).show();
    }

    final query = musicIn(view.id!, kind);
    kind == MusicKind.songs
        ? _SongList(app, session, back, query, sections: this).open()
        : _MusicList(app, session, view, back, query, sections: this).open();
  }

  Future<List<Shelf>> _suggest() async => [
    for (final MusicShelf(:kind, :items) in await session.music.getSuggestions(view.id!))
      Shelf.of(items, id: kind.name, kind: ShelfKind.continueListening),
  ];

  static Titles _name(Titles row) {
    final kind = MusicShelfKind.values.byName(row.id!);
    return Titles(
      musicHeading(MusicShelf(kind: kind, items: row.items)),
      row.items,
      shelf: row.shelf,
      square: true,
    );
  }
}

/// How a list of music is ordered: music_sort.dart in the client.
mixin _MusicOrder on _Narrowing {
  MusicQuery get wish;

  /// Shows another list in the place of this one, which comes back the next time.
  void turnTo(MusicQuery next);

  ({String label, String icon, Action run}) get order => (
    label: '${t('sort')}: ${describeMusicSort(wish.sort)}',
    icon: wish.sort == MusicSort.random
        ? 'sort'
        : wish.order == SortOrder.ascending
        ? 'ascending'
        : 'descending',
    run: _chooseOrder,
  );

  void _chooseOrder() {
    final sorts = wish.kind.sorts;
    menu.show(t('sort'), [
      for (final sort in sorts)
        (
          name: describeMusicSort(sort),
          on: sort == wish.sort,
          choose: () {
            final next = wish.copyWith(sort: sort, isReversed: sort == wish.sort && !wish.isReversed);
            // In the order of names, letters are places in the whole list.
            turnTo(next.isInNameOrder ? next.copyWith(startsWith: () => null) : next);
          },
        ),
    ], detail: (i) => sorts[i] == wish.sort && sorts[i] != MusicSort.random ? t('sort_turn') : null);
  }

  @override
  List<FilterGroup> get filterGroups => wish.kind.filterGroups;

  @override
  FilterChoices get choices => wish.choices;

  @override
  void narrow(FilterChoices choices) => turnTo(wish.copyWith(choices: choices));

  @override
  void reset() => turnTo(wish.copyWith(choices: const FilterChoices(), startsWith: () => null));
}

/// Albums, artists, playlists or genres: MusicListView in the client.
class _MusicList extends _LibraryList with _MusicOrder {
  _MusicList(App app, Session session, BaseItemDto view, Action back, this._start, {super.sections, this.whole})
    : super(
        app,
        session,
        view,
        back,
        ItemQuery(parentId: view.id),
        nested: sections == null,
        shape: _start.kind == MusicKind.genres ? 'wide' : 'square',
      );

  _MusicList.about(App app, Session session, BaseItemDto genre, Action back)
    : this(app, session, genre, back, MusicQuery(MusicKind.albums, genreId: genre.id), whole: genre);

  final MusicQuery _start;

  /// What all of this belongs to, such as a genre, which Play then plays.
  final BaseItemDto? whole;
  late final _kept = MusicListSettings(music: session.music, preferences: session.preferences, start: _start);

  @override
  late MusicQuery wish = _kept.restore();

  @override
  ListSettings? get settings => null;

  @override
  late final filters = session.music.filterOptions(_start);

  @override
  String? get startsWith => wish.startsWith;

  @override
  bool get isInNameOrder => wish.isInNameOrder;

  @override
  bool get canHaveLetters => wish.kind.hasLetters;

  /// Mixing all songs of a library is only what a list of albums says when all of them are there.
  @override
  bool get isPlayable => grid.total > 0 && !isNarrowed && wish.kind == MusicKind.albums;

  @override
  bool get canSurprise => false;

  @override
  void startWith(String? letter) => turnTo(wish.copyWith(startsWith: () => letter));

  @override
  void turnTo(MusicQuery next) {
    _kept.save(next, before: wish);
    wish = next;
    restart();
  }

  @override
  void open() {
    list = session.music.list(wish);
    findLetter = (letter) => session.music.findLetter(wish, letter);
    show();
  }

  /// A random list would be another one each time.
  @override
  void refresh() => wish.sort == MusicSort.random ? null : super.refresh();

  @override
  String get style => sections == null
      ? 'library titled'
      : hasTools
      ? 'library'
      : 'library bare';

  @override
  bool get hasTools => wish.kind.sorts.isNotEmpty || filterGroups.isNotEmpty;

  @override
  int above(web.HTMLElement area) => area.offsetTop + size('overlap') ~/ 2;

  @override
  void addName(web.HTMLElement bar) {
    if (sections == null) add(page.root, 'songs-name type-title', view.name);
  }

  MusicStrip get _strip => app.music ??= MusicStrip(app, session);

  @override
  void addTools(_AddTool button, {required bool playable, required bool surprise}) {
    if (playable) {
      if (whole case final whole?) {
        button(t('play'), () => unawaited(_strip.playWhole(whole)), icon: 'play');
        button(t('shuffle'), () => unawaited(_strip.shuffle(whole)), icon: 'shuffle');
        button(t('instant_mix'), () => unawaited(_strip.playMix(whole)), icon: 'mix');
      } else {
        button(
          t('shuffle'),
          () => unawaited(_strip.playMixed(MusicQuery(MusicKind.songs, parentId: wish.parentId))),
          icon: 'shuffle',
        );
      }
    }
    if (wish.kind.sorts.isNotEmpty) button(order.label, order.run, icon: order.icon, id: 'sort');
    if (filterGroups.isNotEmpty) button(filterLabel(choices.count), filter, icon: 'filter', on: !choices.isEmpty);
  }
}
