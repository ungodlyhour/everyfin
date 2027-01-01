part of 'pages.dart';

extension Libraries on App {
  void libraryPage(Session session, BaseItemDto view, Action back, {ItemQuery? query}) {
    if (view.collectionType == CollectionType.music) return _MusicSections(this, session, view, back).open();
    if (query == null && LibrarySection.of(view).length > 1) {
      return _LibrarySections(this, session, view, back).open();
    }
    final inside = ItemQuery.inside(view);
    final base =
        query ??
        (inside.kinds.isEmpty
            ? ItemQuery(parentId: view.id, kinds: const [BaseItemKind.movie, BaseItemKind.series, BaseItemKind.video])
            : inside);
    _LibraryList(this, session, view, back, base, nested: query != null).open();
  }

  /// Everything of a row that holds only the first of it, in the same shape.
  void wholeRow(Session session, Titles row, Action back) {
    final named = BaseItemDto.of(name: row.name);
    _LibraryList(this, session, named, back, row.shelf!.all!, nested: true, shape: row.shape).open();
  }
}

class _LibraryList with _Narrowing {
  _LibraryList(
    this.app,
    this.session,
    this.view,
    this.back,
    this.base, {
    this.sections,
    this.nested = false,
    this.shape = 'poster',
  });

  final App app;
  final Session session;
  final BaseItemDto view;
  final Action back;
  final _TabbedPlace? sections;
  final bool nested;

  /// Of the cards, unless somebody wants them wide.
  final String shape;
  final ItemQuery base;
  late final section = switch (sections) {
    final _LibrarySections tabs => tabs.section,
    _ => LibrarySection.mixed,
  };
  late final settings = nested
      ? null
      : ListSettings(profile: session.profile, preferences: session.preferences, name: section.settingsNameFor(view));
  late ItemQuery query = settings?.restore(base) ?? base;
  @override
  late final filters = session.library.filterOptions(base);
  late bool wide = settings?.isWide ?? _isWideAtFirst;
  late bool titles = settings?.hasTitles.value ?? true;
  late PagedList<BaseItemDto> list;
  late Future<int> Function(String) findLetter;
  late var shown = (session.played, session.library.revision.value);
  int get space => widthOf('canvas') - 2 * size('gutter') + size('cardGap');
  late LibraryGrid grid = layout();

  bool get _isWideAtFirst => switch (section) {
    LibrarySection.episodes || LibrarySection.studios || LibrarySection.musicVideos => true,
    LibrarySection.folders || LibrarySection.favorites => view.collectionType == CollectionType.musicvideos,
    _ => shape == 'wide',
  };

  /// The letter that all of them begin with.
  String? get startsWith => query.startsWith;
  bool get isInNameOrder => query.isInNameOrder;
  bool get isNarrowed => startsWith != null || !choices.isEmpty;
  bool get canHaveLetters => query.term == null && query.kinds.singleOrNull != BaseItemKind.episode;
  bool get isPlayable => query.playable != null && grid.total > 0;
  bool get canSurprise => query.canSurprise && grid.total > 1;
  void startWith(String? letter) => change(query.copyWith(startsWith: () => letter));

  bool get square => !wide && (shape == 'square' || query.kinds.singleOrNull == BaseItemKind.playlist);
  Titles get format => Titles('', [], wide: wide, square: square, people: !wide && section == LibrarySection.authors);

  /// The one that the remote was on last.
  String? tool;
  LibraryGrid layout() =>
      LibraryGrid(columns: space ~/ (format.width + size('cardGap')), rows: titles && format.shape == 'poster' ? 2 : 3);

  void open() {
    list = session.library.list(query);
    findLetter = (letter) => session.library.findLetter(query, letter);
    show();
  }

  String get style => nested ? 'library alone' : 'library';

  /// Whether there is anything to choose above them.
  bool get hasTools => true;

  /// What is above the first row, which [area] begins with.
  int above(web.HTMLElement area) => nested
      ? size('titleTop') + size('navHeight') + size('photoTools')
      : size('topBar') + 2 * (size('navHeight') + size('buttonGap'));

  void addName(web.HTMLElement bar) {
    if (sections == null) add(bar, nested ? 'type-title' : 'name type-label', view.name);
  }

  void addTools(_AddTool button, {required bool playable, required bool surprise}) =>
      addLibraryTools(button, playable: playable, surprise: surprise);

  /// Asks again for what is in sight, because something has changed.
  void refresh() => list.refresh(firstOnly: true);

  @override
  List<FilterGroup> get filterGroups => query.filterGroups;

  @override
  FilterChoices get choices => query.choices;

  @override
  void narrow(FilterChoices choices) => _narrow(query.copyWith(choices: choices));

  @override
  void reset() => _narrow(query.copyWith(choices: const FilterChoices(), startsWith: () => null));

  void _narrow(ItemQuery next) {
    settings?.saveChoices(next);
    change(next);
  }

  void change(ItemQuery next) {
    query = next;
    restart();
  }

  /// Another list takes the place of this one.
  void restart() {
    grid.index = 0;
    if (grid.part != GridPart.letters) grid.part = GridPart.tools;
    open();
  }

  bool gathering = false;
  @override
  late _Options menu;
  @override
  late Page page;
  late web.HTMLElement count;
  void show() {
    final here = page = app.open(style, back);
    // Everything can be larger since somebody was here last.
    if (layout() case final room when room.columns != grid.columns) grid = room..follow(grid);
    final drawer = menu = _Options(here, 'library-options');
    if (!titles) here.root.classList.add('pictures-only');
    here.resume = show;
    if (nested) _corner(here, session);
    final bar = add(here.root, 'tools');
    addName(bar);
    final buttons = add(bar, 'tool-buttons');
    final highlighted = add(bar, 'highlighted type-label');
    count = add(bar, 'count type-small');
    final rail = add(here.root, 'alphabet');
    final letters = [for (final letter in LibraryGrid.alphabet.split('')) add(rail, 'letter', letter)];
    final area = add(here.root, 'grid');
    final track = add(area, 'track');
    final note = add(area, 'empty');
    final cards = Window<_Card>();
    final shape = format;
    final height = shape.height + (titles ? size('labelHeight') : 0) + size('gridGap');
    final room = heightOf('canvas') - above(area) - size('gridTop');
    final viewport = room - size('gridBottom') + size('gridGap');
    final columns = grid.columns;
    var hasLetters = false;
    var turn = 0;
    Timer? rest;
    final tools = <({String id, web.HTMLElement button, Action run})>[];
    (bool, bool)? availability;

    void pictures() {
      if (!here.root.isConnected) return;
      for (final i in grid.inSight(grid.offset(height, viewport), height, room)) {
        if (cards.has(i)) cards[i].load(session);
      }
    }

    void waitForRest() {
      rest?.cancel();
      rest = Timer(delay('focusDuration'), pictures);
    }

    void draw() {
      if (!here.root.isConnected) return;
      grid.total = list.total ?? 0;
      // A folder of books has nothing to play.
      final playable = isPlayable && list[0]?.type != BaseItemKind.book && session.profile.canPlayMedia;
      final surprise = canSurprise;
      if (availability != (playable, surprise)) {
        availability = (playable, surprise);
        buttons.textContent = '';
        tools.clear();
        addTools(
          (label, run, {required String icon, String? id, bool on = false, bool symbol = false}) {
            final button = _signed(buttons, on ? 'button on' : 'button', icon, label);
            if (symbol) button.classList.add('symbol');
            tools.add((id: id ?? icon, button: button, run: run));
          },
          playable: playable,
          surprise: surprise,
        );
        // Others can come before the one that somebody is on.
        final same = tools.indexWhere((one) => one.id == tool);
        if (same >= 0) grid.tool = same;
        if (list.total != null && hasTools) grid.tool = grid.tool.clamp(0, tools.length - 1);
      }
      if (grid.index >= grid.total && list.total != null && grid.part == GridPart.covers && grid.total > 0)
        grid.jump(grid.index);
      if (list.total == 0 && hasTools && !isNarrowed && list.failure == null && grid.part == GridPart.covers)
        grid.part = GridPart.tools;
      count.textContent = grid.total == 0 ? '' : plural('items', grid.total);
      hasLetters = canHaveLetters && (grid.total >= 40 || startsWith != null || grid.part == GridPart.letters);
      rail.concealed = !hasLetters;
      if (startsWith case final first?) {
        letters[LibraryGrid.alphabet.indexOf(first)].classList.add('current');
      }
      final item = list[grid.index];
      if (!titles && item != null) {
        final caption = captionAnywhere(item);
        highlighted.textContent = [caption.title, ?caption.detail].join(' · ');
      }
      switch (list) {
        case _ when item != null:
          _say(note, '');
        case PagedList(:final failure?):
          _sign(note, failure);
        case PagedList(total: 0) when isNarrowed:
          _offer(note, t('list_no_match'), t('filter_reset'));
        case PagedList(total: 0):
          _say(note, query.filters.contains(ItemFilter.isFavorite) ? t('favorites_hint') : t('library_empty'));
        default:
          _await(note);
      }
      track.style.transform = 'translateY(-${grid.offset(height, viewport)}px)';
      cards.show(grid.kept.where((i) => list[i] != null), (i) {
        final card = _Card(session, track, shape, list[i]!, i, space / columns, columns: columns);
        card.root.style.top = '${height * (i ~/ columns)}px';
        return card;
      }, (card) => card.remove());
      if (!drawer.open && sections?.above != true) {
        here.select(switch (grid.part) {
          GridPart.tools => tools[grid.tool.clamp(0, tools.length - 1)].button,
          GridPart.letters => letters[grid.letter],
          GridPart.covers => item == null ? _lit(note) : cards[grid.index].root,
        });
      }
      if (rest?.isActive != true) pictures();
      if (item == null && list.failure == null) unawaited(list.ensure(grid.index));
    }

    void visit() {
      unawaited(list.visit(grid.index));
      draw();
    }

    void renew() {
      final latest = (session.played, session.library.revision.value);
      if (shown == latest) return;
      shown = latest;
      refresh();
    }

    here.hold = () {
      final item = list[grid.index];
      if (item != null) app.itemMenu(session, item, show);
    };
    final stops = [
      list.revision.listen((_) {
        if (cards.values.any((card) => !identical(list[card.index], card.item))) {
          cards.clear((card) => card.remove());
        }
        draw();
      }),
      session.library.revision.listen((_) {
        renew();
        visit();
      }),
    ];
    here.leave = () {
      for (final stop in stops) {
        stop();
      }
      rest?.cancel();
      cards.clear((card) => card.remove());
    };

    void press(Key key, {bool repeat = false}) async {
      final request = ++turn;
      if (drawer.open) {
        drawer.press(key);
        if (here.active && !drawer.open) draw();
        if (!drawer.open) here.goOn();
        return;
      }
      if (key == Key.back) return back();
      if (key == Key.up && (grid.part == GridPart.tools || !hasTools && grid.row == 0)) {
        if (sections != null) return sections!.focus();
        return here.upToMusic();
      }
      if (key == Key.ok) {
        switch (grid.part) {
          case GridPart.tools:
            return tools[grid.tool.clamp(0, tools.length - 1)].run();
          case GridPart.covers:
            final item = list[grid.index];
            if (item == null) {
              if (list.failure != null) return unawaited(list.retry(grid.index));
              if (list.total == 0) reset();
              return;
            }
            return app.title(session, item, show);
          case GridPart.letters:
            final letter = LibraryGrid.alphabet[grid.letter];
            if (!isInNameOrder) return startWith(startsWith == letter ? null : letter);
            try {
              final to = await findLetter(letter);
              if (!here.active || turn != request) return;
              if (grid.total > 0) grid.index = to.clamp(0, grid.total - 1);
              waitForRest();
              visit();
            } on Exception catch (error) {
              if (here.active && turn == request) _say(note, _explain(error));
            }
            return;
        }
      }
      if (key == Key.down && grid.part == GridPart.tools && grid.total == 0) {
        if (list.failure != null || isNarrowed) {
          grid.part = GridPart.covers;
          draw();
        }
        return;
      }
      final before = grid.index;
      grid.move(key, tools.length, letters: hasLetters, repeat: repeat);
      if (grid.part == GridPart.tools) tool = tools.elementAtOrNull(grid.tool)?.id;
      if (before != grid.index) {
        waitForRest();
        visit();
      } else {
        draw();
      }
    }

    here.press = press;
    here.isBegun = () => drawer.open;
    here.repeat = (key) {
      if (sections?.above == true) return here.press(key);
      press(key, repeat: true);
    };
    here.onChannel = (direction) {
      if (here.focus?.matches('.grid .card') != true) return;
      grid.page(direction);
      waitForRest();
      visit();
    };
    here.control = (request) {
      if (request.isPlay && here.focus?.matches('.grid .card') == true) {
        app.playCard(session, list[grid.index]!, show);
      }
    };
    sections?.attach(here, () {
      grid.part = GridPart.covers;
      draw();
    });
    renew();
    waitForRest();
    visit();
  }
}
