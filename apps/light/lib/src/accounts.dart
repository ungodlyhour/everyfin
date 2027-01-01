part of 'pages.dart';

extension Accounts on App {
  void _showNews() {
    final page = current;
    if (_news.isEmpty || away || page == null || session?.hasVideo == true) return;
    if (page.isA('watch') || page.isA('loading')) return;
    _notice(page, _news.join(' · '));
    _news.clear();
  }

  Future<void> begin({bool signOut = false}) async {
    places = null;
    _endPicks();
    _letGoBelow();
    if (session case final old?) {
      final waiting = open('loading', () {});
      music?.dispose();
      music = null;
      _others = null;
      _together = null;
      _stopArrivals();
      toasts.startOver();
      if (signOut) {
        await old.signOut();
      } else {
        await old.close();
      }
      if (!waiting.active) return;
      session = null;
    }
    if (accounts.active.value case final Account account) {
      accounts.leave(Absence.idle);
      final next = session = Session(platform, account, () => unawaited(_onSignedOut(account)));
      next.followLibraries(() => places?.rearrange());
      next.followPerson();
      next.notices.all.listen((notice) {
        if (next == session) toasts.show(describeNotice(notice), icon: 'server', subject: 'server ${notice.name}');
      });
      next
        ..onPickNews = ((news) => _tellPicks(next, news))
        ..onRefused = ((account) => unawaited(_checkSignIn(account)));
      next.time.onNews = (news, words) => _tellTime(next, news, words);
      next.updateReading();
      next.debugInformation.until.listen((end) {
        if (next != session) return;
        end == null ? _news.remove(t('debug_sharing')) : _news.add(t('debug_sharing'));
        _showNews();
      });
      next.debugInformation.start();
      next.keep(isBusy: () => next.hidden || next.hasVideo || current?.settling?.isActive == true);
      follow(next);
      first(next);
    } else if (accounts.all.value.isNotEmpty) {
      people(askExit);
    } else {
      address(askExit);
    }
  }

  Future<void> _onSignedOut(Account account) async {
    await begin();
    toasts.show(t('signed_out_by_server', {'name': account.userName}), icon: 'signOut');
  }

  void address(Action back) => _ServerChoice(this, back);

  /// The [phone] is where somebody has typed the address.
  void signIn(ServerInfo server, Action back, {Account? person, EntryPage? phone}) =>
      _SignInPage(this, server, back, person: person, phone: phone);
}

/// Returns whether that much fits into a code.
bool paintCode(web.HTMLCanvasElement picture, String text) {
  final QrCode code;
  try {
    code = QrCode(text);
  } on ArgumentError {
    return false;
  }
  final size = code.size + 2 * QrCode.margin;
  picture
    ..width = size
    ..height = size
    // A test has no camera.
    ..setAttribute('data-text', text);
  final context = picture.getContext('2d') as web.CanvasRenderingContext2D;
  for (var y = 0; y < code.size; y++) {
    for (var x = 0; x < code.size; x++) {
      if (code.isDark(x, y)) context.fillRect(x + QrCode.margin, y + QrCode.margin, 1, 1);
    }
  }
  return true;
}
