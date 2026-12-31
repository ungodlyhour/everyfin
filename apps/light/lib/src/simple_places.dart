part of 'pages.dart';

/// Where the remote is among the six places, also for whoever comes back to them.
class _Spot {
  static const greeting = -1;
  int number = 1;
  int column = 0;

  void move(int to) {
    number = to;
    if (to > 0) column = (to - 1) % _SixPlaces.columns;
  }
}

/// The same six targets for opening and for choosing where to keep a title: SixPlaces in the client.
class _SixPlaces {
  _SixPlaces(this.page, this.session, this.spot, {required this.onSelect, this.keeping}) {
    root = add(page.root, keeping == null ? 'six' : 'six keeping');
    _head = add(root, 'six-head');
    if (keeping case final item?) {
      add(_head, 'six-question type-asked', t('simple_where', {'title': item.name ?? ''}));
    } else {
      _greeting = add(add(_head, 'six-side'), 'six-greeting large');
      _words = add(_greeting!, 'type-greeting');
      _today = add(_head, 'six-today type-today');
      _hour = add(_head, 'type-hour');
      tick();
    }
    final grid = add(root, 'six-grid');
    _boxes = [for (var number = 1; number <= 6; number++) _PlaceBox(grid, session, number, keeping: keeping != null)];
    if (keeping == null) {
      _foot = add(root, 'six-else large');
      add(_foot, 'six-digit', '0');
      add(_foot, 'type-otherwise', t('simple_else'));
      add(_foot, 'six-others type-others', t('simple_else_detail'));
      add(_foot, 'glyph chevron');
    } else {
      _foot = add(root, 'six-room type-room');
    }
    _measure(grid);
  }

  static const columns = 3;

  final Page page;
  final Session session;
  final _Spot spot;
  final void Function(int number) onSelect;

  /// The title that somebody looks for a place for.
  final BaseItemDto? keeping;
  late final web.HTMLElement root, _head, _foot;
  web.HTMLElement? _greeting, _words, _today, _hour;
  late final List<_PlaceBox> _boxes;
  late SimplePage _shown;

  bool get _hasPeople => keeping == null && page.app.accounts.all.value.length > 1;

  /// The words are as large as their place has room for, but never too small to read.
  void _measure(web.HTMLElement grid) {
    final box = _boxes.first.root;
    final scale = min(
      box.clientHeight / size('placeHigh'),
      box.clientWidth / size('placeWide'),
    ).clamp(size('placeLeast') / 100, 1.0);
    grid.style.setProperty('--scale', '$scale');
    grid.style.setProperty('--nameSize', '${max(size('leastName'), size('placeName') * scale)}px');
    grid.style.setProperty('--noteSize', '${max(size('leastNote'), size('placeNote') * scale)}px');
  }

  void tick() {
    final now = session.platform.clock.now();
    final name = page.app.accounts.find(session.account.id)?.userName ?? session.account.userName;
    _write(_words!, greet(name, now));
    _write(_today!, formatDay(now));
    _write(_hour!, formatTime(now));
  }

  void draw(SimplePage shown) {
    _shown = shown;
    for (final (index, box) in _boxes.indexed) {
      box.draw(shown.places[index]);
    }
  }

  void light() {
    if (spot.number == _Spot.greeting && !_hasPeople) spot.number = 1;
    page.select(switch (spot.number) {
      _Spot.greeting => _greeting,
      0 => _foot,
      final number => _boxes[number - 1].root,
    });
    if (keeping case final item?) {
      final aimed = _shown.place(max(1, spot.number));
      _write(
        _foot,
        aimed.makesRoomFor(item) ? t('simple_replace', {'title': placeName(aimed, choosing: true)}) : '\u{A0}',
      );
    }
  }

  void select(int number) {
    spot.move(number);
    light();
    onSelect(number);
  }

  void press(Key key) {
    final number = spot.number;
    final next = switch (key) {
      Key.ok => null,
      Key.up when number == 0 => 6 - columns + 1 + spot.column,
      Key.up when number > columns => number - columns,
      Key.up when number > 0 && _hasPeople => _Spot.greeting,
      Key.down when number == _Spot.greeting => 1 + spot.column,
      Key.down when number > 0 && number <= 6 - columns => number + columns,
      Key.down when keeping == null && number > 0 => 0,
      Key.left when number > 0 && (number - 1) % columns != 0 => number - 1,
      Key.right when number > 0 && number % columns != 0 => number + 1,
      _ => number,
    };
    if (next == null) return select(number);
    if (next == number) return key == Key.up ? page.upToMusic() : null;
    spot.move(next);
    light();
  }

  void remove() {
    for (final box in _boxes) {
      box.clear();
    }
    root.remove();
  }
}

/// Keeps its picture for as long as the same is on this place.
class _PlaceBox {
  _PlaceBox(web.Element grid, this.session, this.number, {required this.keeping})
    : root = add(grid, 'six-place large') {
    _inside = add(root, 'six-picture');
  }

  final Session session;
  final int number;
  final bool keeping;
  final web.HTMLElement root;
  late final web.HTMLElement _inside;
  final _pictures = <web.HTMLImageElement>[];
  Object? _drawn;

  void draw(SimplePlace place) {
    final title = placeName(place, choosing: keeping);
    final detail = keeping ? null : describePlace(place);
    final words = !keeping && place.isNew ? place.words : null;
    final now = (place.stamp, place.picture, title, detail, words);
    if (_drawn == now) return;
    _drawn = now;
    clear();
    final isChannel = place.title?.isTvChannel ?? false;
    if (place.picture case final art?) {
      final frame = add(_inside, isChannel ? 'six-logo' : 'six-frame');
      _pictures.add(picture(frame, art, session, pixels(frame.clientWidth), pixels(frame.clientHeight)));
    }
    add(_inside, 'six-shade');
    add(_inside, 'six-digit', '$number');
    final about = add(_inside, 'six-about');
    add(about, 'six-name', title);
    if (detail == null) return;
    final high = _inside.clientHeight;
    final hasLine = words != null && high >= size('wordsFrom');
    final line = add(about, 'six-line');
    if (place.isNew) _face(line, place);
    add(line, 'six-note', words != null && !hasLine ? '$detail · $words' : detail);
    if (hasLine) add(about, high >= size('moreWordsFrom') ? 'six-note six-words' : 'six-note', words);
  }

  /// Whoever has put it there. The plugin has their picture.
  void _face(web.Element line, SimplePlace place) {
    final face = add(line, 'six-face', String.fromCharCodes(place.from!.runes.take(1)).toUpperCase());
    final image = add(face, 'art', null, 'img') as web.HTMLImageElement;
    image.onerror = ((web.Event _) => image.remove()).toJS;
    image.src = '${session.simple.picture(place).replace(queryParameters: {'ApiKey': session.account.token})}';
    _pictures.add(image);
  }

  void clear() {
    for (final image in _pictures) {
      image.removeAttribute('src');
    }
    _pictures.clear();
    _inside.textContent = '';
  }
}
