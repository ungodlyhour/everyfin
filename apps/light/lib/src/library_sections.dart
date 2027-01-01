part of 'pages.dart';

/// A library with a tab for each way to look at it. The tabs outlive the pages below them.
abstract class _TabbedPlace {
  _TabbedPlace(this.app, this.session, this.view, this.back);

  final App app;
  final Session session;
  final BaseItemDto view;
  final Action back;

  /// What a setting remembers each by, and its name.
  List<({String id, String label})> get tabs;
  late int index = tabs
      .indexWhere((tab) => tab.id == session.profile.custom(LibrarySection.startSettingFor(view)).value)
      .clamp(0, tabs.length - 1);
  late _Sections bar;
  bool get above => bar.focused;
  void focus() => bar.focus();
  late bool _preview = back == app.places?.returnHome && (app.places!.preview || app.places!.down);

  void open();

  void attach(Page page, Action content) {
    bar = _Sections(page, [for (final tab in tabs) tab.label], index, (next, preview) {
      index = next;
      _preview = preview;
      open();
    }, focused: _preview)..enter = content;
    _preview = false;
    final press = page.press;
    final leave = page.leave;
    page.press = (key) => above ? bar.press(key) : press(key);
    page.leave = () {
      bar.dispose();
      leave();
    };
  }
}

class _LibrarySections extends _TabbedPlace {
  _LibrarySections(super.app, super.session, super.view, super.back);

  late final sections = LibrarySection.of(view);
  LibrarySection get section => sections[index];

  @override
  late final tabs = [for (final section in sections) (id: section.stored, label: describeSection(section, view))];

  @override
  void open() {
    final query = section.queryFor(view);
    if (query != null) {
      _LibraryList(app, session, view, back, query, sections: this).open();
    } else {
      _LibraryShelves(this).show();
    }
  }
}

/// Genres can number in the hundreds. Ask for the next rows only as they approach.
class _LibraryShelves {
  _LibraryShelves(this.tabs);
  final _LibrarySections tabs;
  Session get session => tabs.session;
  App get app => tabs.app;
  final rows = <Titles>[];
  List<Shelf>? shelves;
  int taken = 0;
  Remote? previous;

  Future<List<Shelf>> fetch() {
    final browse = session.library.browse;
    return switch (tabs.section) {
      LibrarySection.genres => browse.getGenres(tabs.view),
      LibrarySection.upcoming => browse.getUpcoming(tabs.view),
      _ => browse.getSuggestions(tabs.view),
    };
  }

  void show() {
    rows.mark(session.library.change);
    final page = app.open('library shelves', tabs.back);
    final message = add(page.root, 'empty type-heading', '…');
    Cards? cards;
    var loading = false;
    Exception? failure;
    late Action more;

    void select() {
      if (tabs.above) return;
      if (cards == null) {
        page.select(_lit(message));
      } else {
        cards!.draw();
      }
    }

    void open(BaseItemDto item, {bool hold = false}) {
      final remote = previous!;
      final row = rows[remote.row - 1];
      if (remote.column == row.showAll) {
        app.wholeRow(session, row, show);
      } else if (hold) {
        app.itemMenu(session, item, show, onGone: _LibraryShelves(tabs).show);
      } else {
        app.title(session, item, show);
      }
    }

    void draw() {
      if (rows.isEmpty) {
        if (failure case final failure?) {
          _sign(message, failure);
        } else {
          message.textContent = switch (tabs.section) {
            LibrarySection.upcoming => t('upcoming_empty'),
            LibrarySection.suggestions => t('suggestions_empty'),
            _ => t('library_empty'),
          };
        }
      } else {
        message.textContent = '';
        final remote = previous ??= Remote([1, for (final row in rows) row.items.length], row: 1);
        cards = Cards(page, session, remote, rows, [], bind: false)
          ..onTitle = open
          ..draw(select: !tabs.above);
      }
      if (cards == null) select();
    }

    more = () async {
      if (loading || shelves != null && taken >= shelves!.length) return;
      loading = true;
      failure = null;
      try {
        final list = shelves ??= await fetch();
        if (!page.active) return;
        final added = <Titles>[];
        do {
          final end = tabs.section == LibrarySection.genres ? (taken + 3).clamp(0, list.length) : list.length;
          final batch = list.sublist(taken, end);
          await Future.wait(batch.map((shelf) => shelf.ensure()));
          if (!page.active) return;
          for (final shelf in batch) {
            failure ??= shelf.failure.value;
            final items = shelf.items.value ?? const <BaseItemDto>[];
            final showAll = shelf.all != null && (shelf.kind == ShelfKind.genre || shelf.hasMore);
            if (items.isEmpty && !showAll) continue;
            added.add(Titles.fromShelf(session, shelf, items, showAll: showAll));
          }
          taken = end;
        } while (added.isEmpty && rows.isEmpty && taken < list.length);
        if (cards != null) return cards!.append(added);
        rows.addAll(added);
      } on Exception catch (error) {
        failure = error;
      } finally {
        loading = false;
      }
      if (page.active) draw();
    };

    page.press = (key) {
      if (key == Key.back) return tabs.back();
      if (key == Key.up && (previous?.row ?? 1) == 1) return tabs.focus();
      if (key == Key.ok && failure != null && rows.isEmpty) return _LibraryShelves(tabs).show();
      cards?.press(key);
      if (key == Key.down && (previous?.row ?? 0) >= rows.length - 1) more();
    };
    page.hold = () => open(cards!.selected, hold: true);
    page.leave = () => cards?.dispose();
    tabs.attach(page, select);
    if (rows.isEmpty) {
      select();
      more();
    } else {
      draw();
    }
  }
}
