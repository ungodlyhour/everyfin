part of 'pages.dart';

/// A long list with what it belongs to beside it: SplitPage in the client. Left and Right lead from one to the other.
class _Split {
  /// The picture has the shape of a card of that name, and is smaller where less fits below each other.
  _Split(
    Page page,
    this._session, {
    required Artwork? art,
    required String icon,
    required String shape,
    required String? kicker,
    required String? title,
    required String facts,
  }) {
    _face = _corner(page, _session);
    final info = add(page.root, 'split-info');
    _addCover(info, _session, art, icon, width: widthOf(shape), height: heightOf(shape));
    if (kicker != null) add(info, 'label type-small', kicker);
    add(info, 'name type-title', title);
    if (facts.isNotEmpty) add(info, 'facts type-small', facts);
    _panel = add(info, 'entry-actions');
    _choices = add(_panel, 'split-choices');
    _area = add(page.root, 'entries');
    track = add(_area, 'track');
  }

  final Session _session;
  late final web.HTMLElement track;
  late final web.HTMLElement _face, _panel, _choices, _area;
  final options = <({web.HTMLElement button, Action invoke})>[];

  /// What is to fill the places of the covers in the list that nobody has asked for yet.
  final _due = <web.HTMLElement, Action>{};
  Timer? _rest;

  void option(String icon, String label, Action invoke) =>
      options.add((button: _optionRow(_choices, _option(label, invoke, icon: icon)), invoke: invoke));

  /// The list is on its way, and what can be done with it.
  void wait() => waiting(_area);

  /// Takes the place of a list with nothing in it.
  void tell(String words) => add(_area, 'split-empty type-heading', words);

  /// Of those the one [at] this place comes into sight.
  web.HTMLElement reveal(int at) {
    final strip = Strip.around(
      count: options.length,
      step: size('optionHeight'),
      extent: _panel.clientHeight,
      focus: at,
    );
    _choices.style.transform = 'translateY(-${strip.offset}px)';
    return options[at].button;
  }

  /// Brings the row in the place of [focus] as near to the middle as it gets, of [count] as high as [step].
  Strip scroll(int focus, {required int count, required int step}) {
    final strip = Strip.around(
      count: count,
      step: step,
      extent: heightOf('canvas') - size('cornerSpace'),
      focus: focus,
      margin: 2 * size('titleTop'),
    );
    track.style.transform = 'translateY(-${strip.offset}px)';
    _face.concealed = strip.offset > 0;
    return strip;
  }

  /// One row of the list: a picture with text beside it. PictureRow in the client.
  web.HTMLElement row(
    BaseItemDto item, {
    required Artwork? art,
    required ({int width, int height}) shape,
    required String? title,
    String? detail,
    String? story,
    String? length,
    Download? coming,
  }) {
    final row = add(track, 'card entry');
    final cover = _addPlace(row, width: shape.width, height: shape.height);
    void fill() => _fillCover(cover, _session, art, _signOf(item), width: shape.width, height: shape.height);
    art == null ? fill() : _due[cover] = fill;
    _addMarks(cover, item, _session, coming: coming);
    final words = add(row, 'entry-text');
    add(words, 'name type-label', title);
    if (detail != null && detail.isNotEmpty) add(words, 'note type-small', detail);
    if (story != null && story.isNotEmpty) add(words, 'entry-story type-rowStory', story);
    if (length != null) add(row, 'length type-small', length);
    return row;
  }

  /// Asks for the covers of the rows that are there, once the remote rests. It may only be passing them.
  void loadCovers({bool moving = false}) {
    if (moving) {
      _rest?.cancel();
      _rest = Timer(delay('restDelay'), _fill);
    } else if (_rest?.isActive != true) {
      _fill();
    }
  }

  void _fill() {
    for (final MapEntry(key: cover, value: fill) in _due.entries) {
      if (cover.isConnected) fill();
    }
    _due.clear();
  }
}

web.HTMLElement _addCover(
  web.Element parent,
  Session session,
  Artwork? art,
  String icon, {
  required int width,
  required int height,
}) {
  final cover = _addPlace(parent, width: width, height: height);
  _fillCover(cover, session, art, icon, width: width, height: height);
  return cover;
}

web.HTMLElement _addPlace(web.Element parent, {required int width, required int height}) => add(parent, 'cover')
  ..style.width = '${width}px'
  ..style.height = '${height}px';

void _fillCover(
  web.Element cover,
  Session session,
  Artwork? art,
  String icon, {
  required int width,
  required int height,
}) => _pictureOr(cover, session, art, width, height, () => add(cover, 'glyph $icon lacking'));
