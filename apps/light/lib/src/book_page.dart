part of 'pages.dart';

extension BookPages on App {
  /// Opens a book where it was left.
  void read(Session session, BaseItemDto item, Action back) => _BookPage(this, session, item, back).open();

  void readFromStart(Session session, BaseItemDto item, Action back) =>
      _BookPage(this, session, item, back, isFromStart: true).open();

  /// Plays a file of an audiobook [from] a place in it, or else from where somebody was. The files after it follow. Returns
  /// whether it plays.
  Future<bool> hear(Session session, BaseItemDto item, Action back, {Duration? from}) async {
    Future<bool> play(QueuePlayer player) =>
        player.play(item, from: from ?? player.getResumePoint(item, item.resumePosition));
    if (session.isDirected) {
      othersFor(session).play(back, play);
      return true;
    }
    final strip = stripFor(session);
    final start = play(session.player);
    strip.open();
    return start;
  }
}

/// Whether it is something to read, for someone who may. The server leaves it to the apps to ask.
bool _canRead(Session session, BaseItemDto item) => item.type == BaseItemKind.book && session.profile.canPlayMedia;

/// Fetches a book and shows it with the reader for its kind, or says why it cannot be read: BookScreen in the client.
class _BookPage {
  _BookPage(this.app, this.session, this._card, this.back, {this.isFromStart = false});

  final App app;
  final Session session;
  final Action back;
  final bool isFromStart;
  final BaseItemDto _card;
  late Page _page;

  /// The way back is that of the remote alone, also where the book did not come.
  void open() => app.load(
    _load,
    (show) => show(),
    back,
    meanwhile: _wait,
    onFailure: (page) => (page.root.querySelector('.corner') as web.HTMLElement?)?.concealed = true,
  );

  Page _wait() {
    final page = _page = app.open('book-page', back)..press = (key) => key == Key.back ? back() : null;
    waiting(page.root);
    return page;
  }

  /// The first page belongs to it, so that a book that cannot be shown is found out here.
  Future<Action> _load() async {
    try {
      final item = await session.library.getItem(_card.id!);
      final reader = switch (await session.books.open(item)) {
        OpenText(:final epub) => await _openText(item, epub),
        OpenComic(:final comic) => await _openComic(item, comic),
      };
      return () => reader.open(_clear());
    } on Exception catch (error, stack) {
      final reason = explainBook(error);
      if (reason == null) rethrow;
      app.platform.log.error('Could not open a book', error, stack);
      return () => _refuse(reason);
    }
  }

  Future<_Reader> _openText(BaseItemDto item, Epub epub) async {
    final reading = TextReading(epub, make: _printer(app, epub, _lookOf(session)));
    await reading.open(epub.placeAt(isFromStart ? 0 : item.textProgress));
    return _TextReader(app, session, item, back, reading);
  }

  Future<_Reader> _openComic(BaseItemDto item, Comic comic) async {
    final reading = ComicReading(
      comic,
      screenRatio: widthOf('canvas') / heightOf('canvas'),
      view: session.books.preferences.comicViewOn(hasTwoPages: false),
    );
    await reading.open(isFromStart ? 0 : item.page, isPaired: true);
    return _ComicReader(app, session, item, back, reading);
  }

  /// A page with nothing on it. What said why the book did not come before is gone by then.
  Page _clear() {
    final page = _page.active ? _page : _wait();
    page.root.textContent = '';
    return page..isOnWay = false;
  }

  void _refuse(String reason) {
    final page = _clear();
    final box = add(page.root, 'book-missing');
    add(box, 'glyph book');
    add(box, 'type-heading', reason);
    page
      ..select(add(box, 'button', t('back')))
      ..press = (key) => key == Key.back || key == Key.ok ? back() : null;
  }
}
