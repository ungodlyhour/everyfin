part of 'pages.dart';

/// What a card says about a title outside the library, or about the request that it stands for. Instead of a picture it can
/// have a [number].
typedef Dress = ({Caption caption, TitleSign? sign, double? progress, int? number});

/// Null for a title of ours, whose card says what it always does.
typedef Dresser = Dress? Function(BaseItemDto item);

String signIcon(TitleSign sign) => switch (sign) {
  TitleSign.missing => 'add',
  TitleSign.kept => 'lock',
  TitleSign.asked => 'schedule',
  TitleSign.onItsWay => 'onItsWay',
  TitleSign.partlyThere => 'partlyThere',
  TitleSign.there => 'play',
};

/// For cards in a row like [shelf], or anywhere else without one.
Dresser dresser(Outside outside, [Shelf? shelf]) => (item) {
  if (!item.isOutside) return null;
  final requests = outside.requests;
  final entry = _requestBehind(outside, shelf, item);
  final report = requests.reportOf(item);
  final standing = entry?.standing ?? report.standing;
  return (
    caption: switch (shelf?.kind) {
      ShelfKind.forYou when requests.canRequest(item) => (title: nameOutside(item), detail: t('not_in_library')),
      ShelfKind.waitingRequests when entry != null => captionWaiting(requests, item, entry),
      ShelfKind.ownRequests when entry != null => captionOwn(requests, item, entry),
      _ => captionOutside(requests, item),
    },
    sign: requests.signOn(item, entry: entry),
    progress: standing == Standing.loading ? (entry == null ? report.download : entry.download)?.progress : null,
    number: null,
  );
};

/// What stands behind a card in a row of requests.
RequestEntry? _requestBehind(Outside outside, Shelf? shelf, BaseItemDto item) => switch (shelf?.kind) {
  ShelfKind.waitingRequests => outside.discover.waitingFor(item),
  ShelfKind.ownRequests => outside.discover.ownFor(item),
  _ => null,
};

/// Rows where there is always more to see.
const _openEnded = {ShelfKind.forYou, ShelfKind.waitingRequests, ShelfKind.ownRequests};

/// Rows of names to choose from.
const _strips = {ShelfKind.filmGenres, ShelfKind.studios, ShelfKind.seriesGenres, ShelfKind.networks};

/// A row with titles from outside. Empty cards hold its place until they are here.
Titles _outsideTitles(Session session, Shelf shelf) {
  final items = shelf.items.value;
  if (items == null) return _openPlaces(session, shelf);
  if (_strips.contains(shelf.kind)) {
    final name = describeShelf(shelf, today: session.platform.clock.now());
    return Titles(name, items, shelf: shelf, strip: true);
  }

  return Titles.fromShelf(
    session,
    shelf,
    items,
    showAll: _openEnded.contains(shelf.kind) || shelf.hasMore,
    dress: dresser(session.outside, shelf),
  );
}

/// A row of buttons, each as wide as its name.
class _ButtonLine implements _Row {
  _ButtonLine(web.Element parent, Titles titles, int top, this.extent, {String style = ''})
    : root = add(parent, 'row $style') {
    root.style.top = '${top}px';
    titles.note == null ? _addRowTitle(root, titles) : _explain(titles);
    track = add(root, 'track strip');
    for (final (index, item) in titles.items.indexed) {
      final button = add(track, index == titles.current ? 'button current' : 'button');
      if (titles.icons?[index] case final icon?) add(button, 'glyph $icon');
      button.appendChild(web.Text(item.name ?? ''));
      buttons.add(button);
    }
  }

  final web.HTMLElement root;
  final int extent;
  late final web.HTMLElement track;
  final buttons = <web.HTMLElement>[];

  /// Why there is nothing else in the row, in the middle of its place: ErrorPanel in the client.
  void _explain(Titles titles) {
    root
      ..classList.add('failed')
      ..style.height = '${titles.extent}px';
    add(root, 'glyph error');
    add(root, 'type-heading', titles.note);
  }

  @override
  web.HTMLElement at(int column) => buttons[column];

  /// The highlight is in the middle, as far as the row reaches.
  @override
  void scroll(int focus) {
    final button = buttons[focus];
    final room = extent - size('gutter');
    final over = buttons.last.offsetLeft + buttons.last.offsetWidth - room;
    final middle = button.offsetLeft - (room - button.offsetWidth) ~/ 2;
    track.style.transform = 'translateX(-${middle.clamp(0, max(0, over))}px)';
  }

  @override
  void load(int focus) {}

  @override
  void refresh() {}

  @override
  bool take(Titles latest) => false;

  @override
  void remove() => root.remove();
}
