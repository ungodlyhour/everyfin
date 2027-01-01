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
      _LibraryShelves(this, ask: _ask, describeEmpty: _describeEmpty).show();
    }
  }

  Future<List<Shelf>> _ask() {
    final browse = session.library.browse;
    return switch (section) {
      LibrarySection.genres => browse.getGenres(view),
      LibrarySection.upcoming => browse.getUpcoming(view),
      _ => browse.getSuggestions(view),
    };
  }

  String _describeEmpty() => switch (section) {
    LibrarySection.upcoming => t('upcoming_empty'),
    LibrarySection.suggestions => t('suggestions_empty'),
    _ => t('library_empty'),
  };
}

/// The tabs that have rows: what to go on with, what comes, and each genre. There can be hundreds of those, and each is
/// asked for as it comes near.
class _LibraryShelves {
  _LibraryShelves(this._tabs, {required this.ask, required this.describeEmpty, this.dress = _ShelfRows._asItIs});

  final _TabbedPlace _tabs;
  final Future<List<Shelf>> Function() ask;
  final String Function() describeEmpty;
  final Titles Function(Titles row) dress;
  late final _rows = _ShelfRows(_tabs.session, ask: ask, describeEmpty: describeEmpty, resume: show, dress: dress);

  void show() {
    final page = _tabs.app.open('library shelves', _tabs.back);
    page
      ..press = ((key) {
        if (key == Key.back) return _tabs.back();
        if (!_rows.press(key) && key == Key.up) _tabs.focus();
      })
      ..hold = _rows.hold
      ..control = _rows.control
      ..leave = _rows.close;
    _tabs.attach(page, _rows.select);
    _rows.open(page, isLit: () => !_tabs.above);
  }
}
