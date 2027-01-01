part of 'pages.dart';

extension Find on App {
  void searchPage(Session session, Action back, {BaseItemDto? view}) {
    final prefs = session.preferences;
    var typed = '';
    var scope = view;
    var row = 0, column = 0;
    var amongResults = false;
    var resultRow = 1, resultColumn = 0;

    Search openSearch() => Search(
      client: session.client,
      logger: platform.log,
      background: const PageBackground(),
      now: platform.clock.now,
      names: session.names,
      begun: session.home.begun,
      library: scope,
      beyond: _SearchOutside.beyond(session, scope),
    );
    var search = openSearch();

    /// What was found last, to be there at once for whoever comes back.
    ({String typed, List<Shelf> shelves})? found;

    /// The state of the library that it has caught up with.
    var seen = session.library.revision.value;

    void show() {
      final page = open('search', back);
      if (session.usesSimpleHome) page.root.classList.add('bare');
      final field = add(page.root, 'field');
      final keyboard = add(page.root, 'keyboard');
      final note = add(page.root, 'empty');
      final keys = <List<({web.HTMLElement button, Action enter})>>[];
      Cards? results;
      Timer? pause;
      var version = 0;
      Guess? guess;
      var useNumbers = false;
      (bool, String?, String, bool)? layout;
      late Action edit, update, offer;
      final outside = _SearchOutside(
        session,
        onOffers: () => offer(),
        onState: () {
          search = openSearch();
          found = null;
          update();
        },
      );

      void type(String text) {
        typed += text;
        edit();
      }

      void erase() {
        if (typed.isEmpty) return;
        typed = typed.substring(0, typed.length - 1);
        edit();
      }

      void digit(String number) {
        if (!prefs.isSearchPadOn.value) {
          prefs.isSearchPadOn.value = true;
          row = column = 1;
        }
        type(numberKey(number));
      }

      void selectKey() {
        row = row.clamp(0, keys.length - 1);
        column = column.clamp(0, keys[row].length - 1);
        page.select(keys[row][column].button);
      }

      void drawKeys() {
        final read = hasNumberKeys(typed) ? guess?.reading : null;
        field.textContent = typed.isEmpty ? t('search') : [if (read != null) read, withDigits(typed)].join('    ·    ');
        final pad = prefs.isSearchPadOn.value;
        final history = prefs.searches.value;
        final words = typed.isEmpty ? history : guess?.words ?? const <String>[];
        final next = (pad, scope?.id, words.take(3).join('\n'), typed.isEmpty);
        if (layout == next) {
          if (!amongResults || results == null) selectKey();
          return;
        }
        layout = next;
        keys.clear();
        keyboard.textContent = '';
        late web.HTMLElement line;
        void newLine() {
          line = add(keyboard, 'key-row');
          keys.add([]);
        }

        void key(String text, Action enter) {
          keys.last.add((button: add(line, 'button', text), enter: enter));
        }

        keyboard.classList.toggle('pad', pad);
        for (final characters in pad ? const ['123', '456', '789'] : letters) {
          newLine();
          for (final c in characters.split('')) {
            if (pad) {
              key('$c  ${lettersOn(c).toUpperCase()}', () => digit(c));
            } else {
              key(c, () => type(c));
            }
          }
        }
        newLine();
        key(pad ? t('letters') : t('number_keys'), () {
          prefs.isSearchPadOn.value = !pad;
          row = column = pad ? 0 : 1;
          drawKeys();
        });
        if (!pad) keys.last.last.button.classList.add('numberKeys');
        if (pad) key('0', () => digit('0'));
        key(t('space'), () => type(' '));
        key(t('delete'), erase);
        key(t('clear'), () {
          typed = '';
          edit();
        });
        if (view != null) {
          newLine();
          key(scope == null ? t('search_in', {'library': view.name ?? ''}) : t('search_everywhere'), () {
            scope = scope == null ? view : null;
            search = openSearch();
            found = null;
            edit();
          });
        }
        if (words.isNotEmpty) {
          newLine();
          for (final word in words.take(3)) {
            key(word, () {
              typed = word;
              edit();
            });
          }
          if (typed.isEmpty)
            key(t('search_forget'), () {
              prefs.searches.value = [];
              drawKeys();
            });
        }
        if (!amongResults || results == null) selectKey();
      }

      void display(List<Shelf> shelves, {bool complete = false}) {
        final rows = <Titles>[];
        for (final shelf in shelves) {
          if (_SearchOutside.has(shelf)) {
            final row = _outsideTitles(session, shelf);
            if (row.items.isNotEmpty) rows.add(row);
            continue;
          }
          final items = shelf.items.value
              ?.where(
                (item) => item.isProgramme
                    ? item.channelId != null &&
                          session.profile.policy?.enableLiveTvAccess == true &&
                          session.profile.canPlayMedia
                    : platform.canOpen(item) || canListen(item),
              )
              .toList();
          if (items == null || items.isEmpty) continue;
          final titles = Titles.fromShelf(session, shelf, items);
          rows.add(session.usesSimpleHome ? titles.enlarged : titles);
        }
        final before = results;
        outside.unfollow();
        before?.dispose();
        results = null;
        note.textContent = '';
        if (rows.isEmpty && complete) {
          amongResults = false;
          final failure = shelves.map((s) => s.failure.value).nonNulls.firstOrNull;
          note.textContent = failure == null ? t('search_empty', {'term': withDigits(typed)}) : problem(failure);
        }
        if (rows.isNotEmpty) {
          final Remote remote;
          if (amongResults && before != null) {
            remote = _keepPlaces(before.remote, before.rows, rows, buttons: 1);
            resultRow = remote.row;
            resultColumn = remote.column;
          } else {
            remote = Remote([1, for (final row in rows) row.items.length], row: resultRow.clamp(1, rows.length));
            remote.remember(remote.row, resultColumn);
          }
          final cards = results = Cards(
            page,
            session,
            remote,
            rows,
            [],
            width: widthOf('canvas') - size('keyboard') - size('gutter'),
            bind: false,
          )..isLit = () => amongResults;
          outside.follow(shelves, cards, () => display(shelves, complete: true));
          cards.draw(moving: !complete);
        }
        drawKeys();
        page.root.classList.toggle('ready', complete);
      }

      Future<void> find(int request) async {
        bool current() => page.active && request == version;
        try {
          final term = typed.trim();
          final answer = term.isEmpty ? await search.getSuggestions() : await search.find(term, guess: guess);
          if (!current()) return;
          final rows = answer.where((shelf) {
            if (shelf.kind != ShelfKind.itemKind) return true;
            final kind = shelf.all!.kinds.first;
            return LightPlatform.titles.contains(kind) ||
                const {
                  BaseItemKind.liveTvProgram,
                  BaseItemKind.audio,
                  BaseItemKind.musicAlbum,
                  BaseItemKind.musicArtist,
                }.contains(kind);
          }).toList();
          found = (typed: typed, shelves: rows);
          if (term.isEmpty) return offer();
          await _ensure(rows);
          if (current()) display(rows, complete: true);
        } on Exception catch (error) {
          if (current()) note.textContent = problem(error);
        }
      }

      /// Asks again for [shelves], or only for those that a change [about] something could show in.
      Future<void> renew(List<Shelf> shelves, int request, {LibraryChange? about}) async {
        final ours = [
          for (final shelf in shelves)
            if (!_SearchOutside.has(shelf)) shelf,
        ];
        final known = [for (final shelf in ours) shelf.items.value];
        await Future.wait([
          if (about == null)
            for (final shelf in ours) shelf.renew()
          else
            for (final shelf in shelves) shelf.refresh(about),
        ]);
        if (!page.active || request != version) return;
        if (ours.indexed.any((at) => at.$2.items.value != known[at.$1])) display(shelves, complete: true);
      }

      /// What was marked is seen in [shelves] at once. Returns what has changed in the library, if anything has.
      LibraryChange? catchUp(List<Shelf> shelves) {
        final change = _changeSince(session.library, seen);
        seen = session.library.revision.value;
        if (change == null) return null;
        for (final Shelf(:items) in shelves) {
          if (items.value case final before?) items.value = [...before.map(change.applyTo)];
        }
        return change;
      }

      offer = () async {
        final request = version;
        final usual = found;
        if (usual == null || usual.typed.trim().isNotEmpty || typed.trim().isNotEmpty) return;
        final rows = scope == null ? outside.offersAmong(usual.shelves) : usual.shelves;
        await _ensure(rows);
        if (!page.active || request != version) return;
        final change = catchUp(rows);
        display(rows, complete: true);
        if (change != null) unawaited(renew(rows, request, about: change));
        if (scope == null) unawaited(outside.suggest().onError<Exception>((_, _) {}));
      };

      update = () {
        pause?.cancel();
        final request = ++version;
        guess = search.guess(typed);
        if (found case (typed: final before, :final shelves) when before == typed) {
          if (typed.trim().isEmpty) return offer();
          catchUp(shelves);
          display(shelves, complete: true);
          unawaited(renew(shelves, request));
          return;
        }
        display([?guess?.shelf]);
        pause = Timer(delay('searchDelay'), () => find(request));
      };

      edit = () {
        amongResults = false;
        resultRow = 1;
        resultColumn = 0;
        update();
      };
      page.hold = () {
        if (amongResults && results?.selected.id != null) itemMenu(session, results!.selected, show);
      };
      outside.open();
      session.names.want();
      final stop = session.names.revision.listen((_) {
        if (hasNumberKeys(typed)) update();
      });
      page.leave = () {
        pause?.cancel();
        stop();
        outside.close();
        results?.dispose();
      };
      page.onDigit = (value) {
        if (value == '-') return;
        useNumbers = true;
        digit(value);
      };
      page.press = (key) {
        final goToResults = useNumbers && key == Key.ok;
        useNumbers = false;
        if (key == Key.back) {
          if (hasNumberKeys(typed)) return erase();
          return back();
        }
        final cards = results;
        if (goToResults) {
          amongResults = true;
          cards?.draw();
          return;
        }
        if (cards == null) amongResults = false;
        if (amongResults && cards != null) {
          final remote = cards.remote;
          if (key == Key.left && remote.column == 0) {
            amongResults = false;
            return selectKey();
          }
          if (key == Key.up && remote.row == 1) return page.upToMusic();
          if (key == Key.ok) {
            final term = hasNumberKeys(typed) ? guess?.reading ?? withDigits(typed).trim() : typed.trim();
            final row = cards.rows[remote.row - 1];
            if (row.waiting) return unawaited(row.shelf!.retry());
            if (term.isNotEmpty) prefs.rememberSearch(term);
            if (cards.selected.id == null) return showAllOutside(session, row, show);
            return title(session, cards.selected, show);
          }
          if (remote.move(key)) {
            resultRow = remote.row;
            resultColumn = remote.column;
            cards.draw(moving: true);
          }
          return;
        }
        switch (key) {
          case Key.ok:
            return keys[row][column].enter();
          case Key.up:
            if (row == 0) return page.upToMusic();
            row--;
          case Key.down:
            row++;
          case Key.left:
            column--;
          case Key.right:
            if (column == keys[row].length - 1 && cards != null) {
              amongResults = true;
              return cards.draw();
            }
            column++;
          default:
            return;
        }
        selectKey();
      };
      update();
    }

    show();
  }

  /// Null if nothing has.
  LibraryChange? _changeSince(Library library, int revision) => switch (library.revision.value - revision) {
    0 => null,
    1 => library.change,
    _ => const LibraryChange.anything(),
  };

  Future<void> _ensure(List<Shelf> rows) => Future.wait([
    for (final row in rows)
      if (!_SearchOutside.has(row)) row.ensure(),
  ]);
}
