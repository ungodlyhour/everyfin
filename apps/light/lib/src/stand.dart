part of 'pages.dart';

typedef _StandAction = ({String icon, String label, bool isMain, Action choose});

/// The page of a title that is not ours: what it is about, a note that always has the same room, what there is to do about
/// it, and rows below. It finds its places again when it opens another time.
class _Stand {
  _Stand(this.app, this.session, this.back, {required this.style});

  final App app;
  final Session session;
  final Action back;

  /// Has as many units for the note as the size of this name with "Height".
  final String style;

  late void Function(BaseItemDto) onTitle, onHold;

  /// Opens the rest of what it is about.
  late Action onStory;

  /// Hears whenever the highlight has moved.
  Action? onMove;

  late Page page;
  late web.HTMLElement note;
  late web.HTMLElement _face, _hero, _copy, _line;
  late Backdrop _backdrop;
  Cards? _cards;

  List<Titles> rows = const [];
  Remote remote = Remote([1]);
  final _stops = Stops<web.HTMLElement>();

  /// What had the highlight above the rows, to find it again when something else comes before it.
  String? _stop;

  BaseItemDto get selected => _cards!.selected;

  Page open(Artwork? behind) {
    page = app.open('detail stands $style outside', back);
    _backdrop = Backdrop(page, session)..show(behind);
    _face = _corner(page, session);
    _hero = add(page.root, 'hero');
    _copy = add(_hero, 'copy titled');
    note = add(_hero, 'stand-note');
    _line = add(_hero, 'actions');
    return page;
  }

  void draw(BaseItemDto item, List<_StandAction> actions, List<Titles> latest) {
    _cards?.dispose();
    _stops.clear();
    _copy.textContent = '';
    if (_TitleHead(_copy, session, item).story case final story?) {
      _stops
        ..line()
        ..add('story', story, onStory);
    }
    _stops.line();
    _line.textContent = '';
    for (final action in actions) {
      final button = add(_line, 'button');
      add(button, 'glyph ${action.icon}');
      button.appendChild(web.Text(action.label));
      _stops.add(action.label, button, action.choose);
    }
    remote = _keepPlaces(remote, rows, latest, buttons: _stops.elements.length);
    rows = latest;
    final main = actions.firstWhere((action) => action.isMain, orElse: () => actions.first);
    remote.remember(0, _stops.find(_stop) ?? _stops.find(main.label)!);
    final head = size('detailHeight') + size('${style}Height') + size('buttonsHeight') + size('detailSpace');
    final cards = _cards = Cards(page, session, remote, rows, _stops.elements, bind: false, head: head)
      ..onAction = (() => _stops.choose(remote.column))
      ..onTitle = onTitle
      ..onHold = onHold;
    cards.track.appendChild(_hero);
    page.press = (key) {
      _pressAbove(_stops, cards, key);
      if (page.active) _update();
    };
    page.hold = () => onHold(selected);
    cards.draw();
    _update();
  }

  void _update() {
    _face.concealed = remote.row != 0;
    if (remote.row == 0) _stop = _stops.nameAt(remote.column);
    onMove?.call();
  }

  /// What is said about the titles in the rows may have changed.
  void refresh() => _cards?.refresh();

  void dispose() {
    _cards?.dispose();
    _backdrop.dispose();
  }
}

/// The remote for the rows in [now] below so many [buttons]. Each that was among those [before] keeps its place, and the
/// highlight stays on what it was on.
Remote _keepPlaces(
  Remote remote,
  List<Titles> before,
  List<Titles> now, {
  required int buttons,
  String? Function(String id)? heirOf,
}) {
  String nameOf(Titles row) => row.id ?? row.name;
  final next = Remote([buttons, for (final row in now) row.items.length])..remember(0, remote.at(0));
  for (final (index, row) in now.indexed) {
    final old = before.indexWhere((earlier) => nameOf(earlier) == nameOf(row));
    if (old < 0) continue;
    final column = remote.at(old + 1);
    final id = before[old].items[column].id;
    final heir = id == null ? null : heirOf?.call(id) ?? id;
    final same = heir == null ? -1 : row.items.indexWhere((item) => item.id == heir);
    next.remember(index + 1, same < 0 ? column : same);
  }
  if (remote.row == 0 || before.isEmpty) return next;
  final at = now.indexWhere((row) => nameOf(row) == nameOf(before[remote.row - 1]));
  return next..row = at < 0 ? min(remote.row, now.length) : at + 1;
}
