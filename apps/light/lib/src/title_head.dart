part of 'pages.dart';

/// What a title is: its name, the facts worth knowing first, and the start of its story. DetailsHeading in the client.
class _TitleHead {
  /// The [badges] are about its file. They have their place where there is to be a file, also while nobody knows more of
  /// it.
  _TitleHead(web.Element parent, this._session, this._item, {BaseItemDto? version, List<FileBadge> badges = const []})
    : _version = version,
      _hasBadges = _session.preferences.hasFileBadges.value && _item.hasFile {
    final words = add(parent, 'copy-lines');
    final lines = [
      _addName(words),
      if (_item.type == BaseItemKind.episode) add(words, 'type-heading', _item.name),
      if (_item.type == BaseItemKind.musicVideo && _item.artists.isNotEmpty)
        add(words, 'type-heading', _item.artists.join(', ')),
      if (_item.taglines.firstOrNull case final tagline? when tagline.isNotEmpty) add(words, 'tagline', tagline),
      _facts = add(words, 'copy-facts'),
      if (_hasBadges) _addBadges(words, badges),
      add(words, 'credits type-credit', describeCredits(_item)),
    ];
    tellTime();
    final most = lines.length > (_hasBadges ? 5 : 4) ? 2 : 3;
    story = _addStory(parent, describeSuggestion(_session.outside.mixed.reasonOf(_item)), _item, words, most: most);
  }

  /// Longer names than this are written smaller, so they still fit.
  static const _longName = 44;

  final Session _session;
  final BaseItemDto _item;
  final BaseItemDto? _version;
  final bool _hasBadges;
  late final web.HTMLElement _facts;

  /// Null when there is no more to say than is there.
  late final web.HTMLElement? story;

  /// The time a film ends moves on.
  void tellTime() {
    _facts.textContent = '';
    factsLine(
      _facts,
      describeFacts(_item, version: _version, now: _session.platform.clock.now(), hasPicture: !_hasBadges),
    );
  }

  web.HTMLElement _addName(web.Element parent) {
    final name = (_item.type == BaseItemKind.episode ? _item.seriesName : null) ?? _item.name ?? '';
    final title = add(parent, name.length > _longName ? 'heading long' : 'heading', name);
    if (_item.logo case final logo?) {
      title.classList.add('logo');
      final image = picture(title, logo, _session, pixels(size('logoWidth')), pixels(size('logoHeight')));
      image.onload = ((web.Event _) => title.classList.add('pictured')).toJS;
    }
    return title;
  }
}

web.HTMLElement _addBadges(web.Element parent, List<FileBadge> badges) {
  final line = add(parent, 'file');
  for (final badge in badges) {
    add(line, badge.isSpecial ? 'special ${badge.kind.name}' : '', badge.text);
  }
  return line;
}

/// The start of the story of [item] below its [words], in as many lines as there is room for, and no more than [most].
/// Its place stays where there is none.
web.HTMLElement? _addStory(
  web.Element parent,
  String? reason,
  BaseItemDto item,
  web.HTMLElement words, {
  required int most,
}) {
  final line = size('bodyLine') / 10;
  final around = 2 * size('storySpace');
  final room = size('detailHeight') - size('headFoot') - words.offsetHeight - size('storyAbove') - around;
  final lines = (room ~/ line).clamp(1, most);
  final place = add(parent, 'story-place')..style.height = '${(lines * line).ceil() + around}px';
  final text = plainText([?reason, ?item.overview].join(' '));
  if (text.isNotEmpty) return _storyIn(place, text, lines: lines);
  return hasAbout(item) ? _storyIn(place, t('about_more'), lines: lines, style: 'none') : null;
}

/// The start of a longer [text] in so many [lines], for the remote to open the rest: Story in the client.
web.HTMLElement _storyIn(web.Element place, String text, {required int lines, String style = ''}) {
  final story = add(place, 'story-stop');
  add(story, 'overview $style', text).style.setProperty('-webkit-line-clamp', '$lines');
  return story;
}

/// Does what changes what the server knows of a title, and shows that.
typedef _Mark = void Function(Future<UserItemDataDto> Function() work);

/// For a page that has no button for it.
MenuChoice _favoriteChoice(Session session, BaseItemDto item, _Mark mark) => (
  icon: item.isFavorite ? 'favorite' : 'favoriteBorder',
  label: item.isFavorite ? t('favorite_remove') : t('favorite_add'),
  choose: () => mark(() => session.library.setFavorite(item.id!, isFavorite: !item.isFavorite)),
);

/// A [key] on a page that has rows of [cards] below these [stops].
void _pressAbove(Stops<web.HTMLElement> stops, Cards cards, Key key) {
  final remote = cards.remote;
  final next = remote.row == 0 ? stops.lead(remote.column, key) : null;
  if (next == null) return cards.press(key);
  remote.remember(0, next);
  cards.draw(moving: true);
}

/// A page about one thing: what it is, what to do with it, and rows of what belongs to it. DetailsPage in the client. The
/// remote starts on the buttons.
class _HeadedPage {
  /// The [stops] of one that is opened again know where somebody was.
  _HeadedPage(this.page, this.session, Artwork? behind, {required this.stops}) {
    _backdrop = Backdrop(page, session)..show(behind);
    _face = add(page.root, 'corner');
    avatar(_face, session, session.account);
    hero = add(page.root, 'hero');
    copy = add(hero, 'copy titled');
    _actions = add(hero, 'actions');
    _choices = add(hero, 'actions choices');
  }

  final Page page;
  final Session session;
  final Stops<web.HTMLElement> stops;

  /// What there is to do, which comes first for the remote.
  final buttons = <web.HTMLElement>[];
  late final Backdrop _backdrop;
  late final web.HTMLElement _face, hero, copy, _actions, _choices;
  late Cards cards;
  bool _hasCards = false;
  Remote get remote => cards.remote;

  /// Hears whenever the highlight has moved.
  Action? onMove;

  bool get isAbove => remote.row == 0;

  /// Takes away what stands above the rows, to say it anew.
  void clear() {
    for (final part in [copy, _actions, _choices]) {
      part.textContent = '';
    }
    stops.clear();
    buttons.clear();
  }

  /// The [story] is a stop of its own, which opens the rest of it.
  void tell(web.HTMLElement? story, Action open) {
    if (story == null) return;
    stops.line();
    stops.add('story', story, open);
  }

  /// The highlight finds a button by its [id] when its icon or its words are others.
  void button(String icon, String label, Action act, {String? id}) {
    if (buttons.isEmpty) stops.line();
    buttons.add(_signed(_actions, icon, label));
    stops.add(id ?? icon, buttons.last, act);
  }

  /// Says whether [item] was watched, and [mark]s it otherwise.
  void watched(BaseItemDto item, _Mark mark) => button(
    item.isPlayed ? 'watched' : 'check',
    t('watched'),
    () => mark(() => session.library.setPlayed(item.id!, isPlayed: !item.isPlayed)),
    id: 'watched',
  );

  void favorite(BaseItemDto item, _Mark mark) => button(
    item.isFavorite ? 'favorite' : 'favoriteBorder',
    t('favorite'),
    () => mark(() => session.library.setFavorite(item.id!, isFavorite: !item.isFavorite)),
    id: 'favorite',
  );

  /// What is in force before playing, and the way to something else.
  void choice(String icon, String label, Action act) {
    if (_choices.childElementCount == 0) stops.line();
    stops.add(icon, _signed(_choices, icon, label), act);
  }

  web.HTMLElement _signed(web.Element parent, String icon, String label) {
    final button = add(parent, 'button $icon');
    add(button, 'glyph $icon');
    button.appendChild(web.Text(label));
    return button;
  }

  /// Everything above the rows.
  int get height =>
      size('detailHeight') +
      size('buttonsHeight') +
      size('detailSpace') +
      (_choices.childElementCount == 0 ? 0 : size('choicesHeight'));

  /// Puts [rows] below all that. Where the highlight was before is in [at], and which of the stops it was on [name]d.
  Cards show(List<Titles> rows, Remote at, {String? name, int above = 0}) {
    hero.style.top = '-${height}px';
    at.change(0, stops.elements.length, stops.find(name) ?? at.at(0));
    cards = Cards(page, session, at, rows, stops.elements, head: height, above: above, bind: false)
      ..onAction = () => stops.choose(at.column);
    cards.track.appendChild(hero);
    _hasCards = true;
    page
      ..press = press
      ..hold = () => cards.onHold?.call(cards.selected);
    return cards;
  }

  /// The button that the highlight begins on.
  int get first => stops.elements.indexOf(buttons.first);

  String? get name => isAbove ? stops.nameAt(remote.column) : null;

  void press(Key key) {
    _pressAbove(stops, cards, key);
    if (page.active) settle();
  }

  void settle() {
    reveal(isAbove ? remote.column : null);
    onMove?.call();
  }

  /// Brings the stop in the place of [at] into sight, where its line is longer than the page. Null while the highlight is
  /// further down.
  void reveal(int? at) {
    _face.concealed = at == null;
    if (at == null) return;
    final button = stops.elements[at];
    final line = button.parentElement! as web.HTMLElement;
    final over = button.offsetLeft + button.offsetWidth - line.clientWidth;
    line.style.transform = 'translateX(-${max(0, over)}px)';
  }

  void dispose() {
    if (_hasCards) cards.dispose();
    _backdrop.dispose();
  }
}
