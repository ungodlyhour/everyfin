part of 'pages.dart';

extension CarePicking on App {
  /// Looks for a title in the helper's own libraries: pickTitle in the client. What is chosen does not open.
  Future<void> pickTitle(Session session, String heading, Action back, void Function(BaseItemDto title) choose) async {
    final page = current!;
    final canWatchChannels = session.profile.policy?.enableLiveTvAccess == true;
    final libraries = await _hold(
      page,
      () => session.care.findLibraries(canWatchChannels: canWatchChannels),
      describe: _describeCareProblem,
    );
    if (libraries == null) return;
    void list(String title, PagedList<BaseItemDto> items) =>
        (_PickList(this, session, back, title, choose)..items = items).show();
    _Drawer(page).ask(heading, [
      _option(
        t('search'),
        () => typeWords(t('search'), back, (text) {
          final term = text.trim();
          if (term.isEmpty) return back();
          list(term, session.library.list(Care.titlesIn(null, term: term)));
        }),
        icon: 'search',
      ),
      for (final library in libraries)
        _option(
          library.name ?? t('channels'),
          () => list(
            library.name ?? t('channels'),
            library.collectionType == CollectionType.livetv
                ? session.liveTv.listChannels()
                : session.library.list(Care.titlesIn(library)),
          ),
          icon: _iconOf(library),
        ),
    ]);
  }

  /// One line of text, for which the TV has its keyboard.
  void typeWords(String title, Action back, void Function(String text) done, {String initial = ''}) =>
      _typeOn(open('credentials', back), title, done, initial: initial);
}

/// A field to type in, and a button for when that is [done].
void _typeOn(Page page, String title, void Function(String text) done, {String? detail, String initial = ''}) {
  final form = Menu(page, title);
  if (detail != null) add(form.panel, 'typing-help type-body', detail);
  final field = form.input('', value: initial);
  form.button(t('done'), () => done(field.value));
}

/// Titles to choose one of, in the usual size.
class _PickList extends _LargeList {
  _PickList(super.app, super.session, super.back, this.title, this._choose);

  final void Function(BaseItemDto) _choose;

  @override
  final String title;
  @override
  String get titleStyle => 'pick-title type-title';
  @override
  List<_Large> get tabs => const [];
  @override
  void show() {
    super.show();
    page!.root.classList.add('picking');
    avatar(add(page!.root, 'corner'), session, session.account);
  }

  @override
  void choose(BaseItemDto item) => _choose(item);
  @override
  void play(BaseItemDto item) => _choose(item);
  @override
  _Sheet newSheet(web.HTMLElement area, PagedList<BaseItemDto> items, int index) =>
      _PickSheet(this, area, items, index);
}

class _PickSheet extends _Sheet {
  _PickSheet(super.list, super.area, super.items, super.index);

  static final _shape = Titles('', [], wide: true);
  int get _space => widthOf('canvas') - 2 * size('gutter') + size('cardGap');

  @override
  int get columns => _space ~/ (_shape.width + size('cardGap'));
  @override
  int get step => _shape.height + size('labelHeight') + size('gridGap');
  @override
  _SheetCard newCard(int index) => _PickCard(
    _Card(list.session, track, _shape, items[index]!, index, _space / columns, columns: columns)
      ..root.style.top = '${step * (index ~/ columns)}px',
  );
}

class _PickCard implements _SheetCard {
  _PickCard(this._card);

  final _Card _card;
  @override
  BaseItemDto get item => _card.item;
  @override
  int get index => _card.index;
  @override
  web.HTMLElement get root => _card.root;
  @override
  void load(Session session) => _card.load(session);
  @override
  void remove() => _card.remove();
}
