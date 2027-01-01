part of 'pages.dart';

extension OutsideLists on App {
  /// A long list of titles that are not from our library. One that comes from [suggestions] closes when those go.
  void outsideList(
    Session session,
    String title,
    PagedList<BaseItemDto> list,
    Action back, {
    Observable<Shelf?>? suggestions,
    int index = 0,
  }) {
    final page = open('outside outside-list library', back);
    if (page.bar == null) _corner(page, session);
    add(page.root, 'list-name type-title', title);
    final window = add(page.root, 'grid');
    final track = add(window, 'track');
    final note = add(page.root, 'empty');
    final format = Titles('', [], dress: dresser(session.outside));
    final space = widthOf('canvas') - 2 * size('gutter') + size('cardGap');
    final height = format.height + size('labelHeight') + size('gridGap');
    final grid = LibraryGrid(columns: space ~/ (format.width + size('cardGap')))..index = index;
    final cards = Window<_Card>();
    Timer? rest;

    void pictures() {
      final top = grid.first * height;
      for (final i in grid.inSight(top, height, (heightOf('canvas') - window.offsetTop - size('gridTop')).toInt())) {
        if (cards.has(i)) cards[i].load(session);
      }
    }

    void draw({bool moving = false}) {
      grid.total = list.total ?? 0;
      if (grid.total > 0) grid.jump(grid.index);
      track.style.transform = 'translateY(-${grid.first * height}px)';
      cards.show(grid.kept.where((i) => list[i] != null), (i) {
        final card = _Card(session, track, format, list[i]!, i, space / grid.columns, columns: grid.columns);
        card.root.style.top = '${height * (i ~/ grid.columns)}px';
        return card;
      }, (card) => card.remove());
      final isEmpty = list.total == 0 || list.total == null && list.failure != null;
      if (list.failure case final failure? when isEmpty) {
        _sign(note, failure);
      } else if (list.total == null) {
        _await(note);
      } else {
        _say(note, isEmpty ? t('library_empty') : '');
      }
      page.select(
        isEmpty
            ? _lit(note)
            : cards.has(grid.index)
            ? cards[grid.index].root
            : null,
      );
      rest?.cancel();
      if (moving) {
        rest = Timer(delay('restDelay'), pictures);
      } else {
        pictures();
      }
    }

    void visit() {
      unawaited(list.visit(grid.index));
      draw(moving: true);
    }

    void resume() => outsideList(session, title, list, back, suggestions: suggestions, index: grid.index);
    page.resume = resume;
    final stops = [
      list.revision.listen((_) => draw()),
      session.outside.requests.revision.listen((_) {
        for (final card in cards.values) {
          card.refresh();
        }
      }),
      ?suggestions?.listen((row) => row == null ? back() : null),
    ];
    page.hold = () {
      if (list[grid.index] case final item?) itemMenu(session, item, resume);
    };
    page.press = (key) {
      if (key == Key.back) return back();
      if (key == Key.ok) {
        final item = list[grid.index];
        return item == null ? unawaited(list.retry(grid.index)) : this.title(session, item, resume);
      }
      if (key == Key.up && grid.row == 0) return page.upToMusic();
      grid.move(key, 0, letters: false);
      visit();
    };
    page.onChannel = (direction) {
      grid.page(direction);
      visit();
    };
    page.control = (request) {
      if (request.isPlay) {
        if (list[grid.index] case final item?) playCard(session, item, resume);
      }
    };
    page.leave = () {
      rest?.cancel();
      for (final stop in stops) {
        stop();
      }
      cards.clear((card) => card.remove());
    };
    draw();
    unawaited(list.visit(grid.index));
  }

  /// All of what [row] is the start of.
  void showAllOutside(Session session, Titles row, Action back) {
    switch (row.shelf) {
      case Shelf(kind: ShelfKind.waitingRequests):
        requestLists(session, RequestFilter.waiting, back);
      case Shelf(kind: ShelfKind.ownRequests):
        requestLists(session, RequestFilter.own, back);
      case Shelf(kind: ShelfKind.forYou, :final items):
        final suggestions = session.outside.mixed.row;
        outsideList(session, row.name, PagedList.of(items.value!), back, suggestions: suggestions);
      case Shelf(:final whole?):
        outsideList(session, row.name, whole(), back);
      case _:
        break;
    }
  }

  /// Everything of a genre, studio or network.
  void outsideSubject(Session session, BaseItemDto subject, Action back) => outsideList(
    session,
    subject.name ?? '',
    session.outside.requests.newList(SeerrList.about(subject.outside!)),
    back,
  );
}
