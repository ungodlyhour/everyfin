part of 'pages.dart';

/// Who is here, in the corner of a page without the bar.
web.HTMLElement _corner(Page page, Session session) {
  final corner = add(page.root, 'corner');
  avatar(corner, session, session.account);
  page.app.music?.settle(page);
  return corner;
}

/// The song comes along to [page] from the one below, and goes back there with what this returns.
Action _bringSong(Page page) {
  final app = page.app;
  final below = app.music?.page;
  if (below == null || below == page) return () {};
  app.music!.attach(page);
  return () {
    if (below.root.isConnected) app.music?.attach(below);
  };
}

/// The corner of a page that says how something goes, once there has been a first page. Until then nobody has gone anywhere.
void _cornerOnWay(Page page) {
  // One way leads back to a page below the people.
  if (page.bar != null || page.app.places == null || page.app._below.lastOrNull?.holds == _isAboutPeople) return;
  _corner(page, page.app.session!);
}

/// The remote in the corner of a [page] without the bar. Up from the top of the page leads there, and OK to the people:
/// ScreenCorner in the client.
class _CornerStop {
  _CornerStop(this._page);

  final Page _page;
  bool isSelected = false;

  /// What has the highlight once the remote is back on the page.
  web.HTMLElement? _under;

  web.HTMLElement? get _corner => _page.root.querySelector('.corner:not([hidden])') as web.HTMLElement?;
  bool get isThere => _corner != null;

  void enter() {
    final corner = _corner;
    if (corner == null) return;
    _under = _page.focus;
    _page.highlight(corner);
    isSelected = true;
  }

  void remember(web.HTMLElement? next) => _under = next;

  /// Whether anything is noted can change while the page is there.
  void update() {
    final sign = _page.root.querySelector('.corner .unnoted') as web.HTMLElement?;
    sign?.concealed = _page.app.session?.isUnnoted.value != true;
  }

  void leave() {
    if (!isSelected) return;
    isSelected = false;
    _page.highlight(_under);
  }

  bool press(Key key) {
    if (!isSelected) return false;
    switch (key) {
      case Key.ok:
        _page.app.offerPeople(_page);
      case Key.left when _page.song != null:
        leave();
        _page.song!.select();
      case Key.down || Key.left || Key.back:
        leave();
      case Key.up || Key.right:
        break;
    }
    return true;
  }
}
