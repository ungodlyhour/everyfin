part of 'pages.dart';

/// The page with the picture of what plays.
abstract interface class _Stage {
  Page get page;
  bool get isForChannels;

  /// Lets another page have what plays. Returns whether there is more on this one, such as the guide.
  bool giveWay();

  /// Goes, if what it waited for does not come.
  void checkWait();
}

bool _isStage(String name) => name.split(' ').any(const {'watch', 'live-tv'}.contains);

/// The pages for what begins by itself: SessionHost in the client.
extension on App {
  /// Brings the picture over whatever somebody is doing here, and leads back to that.
  void _bringUp(Session session) {
    if (session != this.session || !session.hasVideo) return;
    final item = session.player.state.value.item;
    final isForChannels = item?.isTvChannel ?? false;
    final old = _stage;
    if (old != null && old.isForChannels == isForChannels) return;
    music?.dismiss();
    // These make way for another page by themselves.
    if (current!.isA('loading') || current!.isA('held')) {
      web.window.requestAnimationFrame(((num _) => _bringUp(session)).toJS);
      return;
    }

    if (old != null) _uncoverAll(old.page);
    final page = current!;
    final isKept = old?.giveWay() ?? true;
    if (isKept) _stay(page, _isStage);
    final back = isKept ? () => _returnTo(page) : page.back;
    if (isForChannels && !session.usesSimpleHome) {
      return _LivePage(open('live-tv', back), session, fromCard: true).adopt(item!);
    }

    final screen = _screen(session, back);
    if (isForChannels && screen is _SimpleWatch) screen.follow();
    screen
      ..start((_) async => true)
      ..checkWait();
  }

  /// A song has no picture, so the page for that goes first.
  void _clearStage() {
    final old = _stage;
    if (old == null) return;
    _uncoverAll(old.page);
    if (!old.giveWay()) old.page.back();
  }

  void _returnTo(Page page) {
    session?.watched();
    if (!_isBelow(page)) return startAgain();
    _comeBack(page);
    if (page.isA('live-tv')) page.onShow?.call();
  }

  /// Takes away whatever lies over [page].
  void _uncoverAll(Page page) {
    for (var over = current!; over != page; over = current!) {
      over.back();
    }
  }
}
