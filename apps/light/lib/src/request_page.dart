part of 'pages.dart';

/// Opens the page about a request that waits, over [page], once there is a name to ask about.
void _openRequest(Page page, BaseItemDto card, RequestEntry entry, Action back) {
  void open(BaseItemDto named) => _RequestPage(page.app, page.app.session!, named, entry, back).show();
  if (card.name != null) return open(card);
  var named = card;
  final cards = page.app.session!.outside.requests.cards;
  unawaited(
    _attempt(page, () async => named = await cards.get(entry.request.title)).then((worked) {
      if (worked && page.active) open(named);
    }),
  );
}

/// What somebody asked for, for whoever decides: who it was, how much would come, and what it is about. All that matters
/// for a yes is known before it opens, so that nobody waits for the buttons.
class _RequestPage {
  _RequestPage(this.app, this.session, BaseItemDto card, RequestEntry entry, this.back)
    : _visit = RequestVisit(card, entry, session.outside.requests);

  final App app;
  final Session session;
  final Action back;
  final RequestVisit _visit;
  Requests get _requests => session.outside.requests;

  late final _Stand _stand = _Stand(app, session, back, style: 'wish')
    ..onTitle = ((_) => _openTitle())
    ..onHold = ((_) => _openTitle())
    ..onStory = (() => app.about(_visit.item, show));

  void show() {
    final page = _stand.open(_visit.item.backdrop ?? _visit.item.wide)..resume = show;
    // Also after a no, when it may be decided all the same.
    final stop = _requests.acts.listen((_) => unawaited(_load()));
    page.leave = () {
      stop();
      _stand.dispose();
    };
    _draw();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await _visit.load();
    } on Exception {
      // What the list knows of it has to do.
      return;
    }
    _drawSoon();
  }

  void _drawSoon() {
    final page = _stand.page;
    if (!page.root.isConnected) return;
    if (page.active) return _draw();
    page.whenBrowsing = () {
      page.whenBrowsing = null;
      _drawSoon();
    };
  }

  void _draw() {
    final RequestVisit(:entry, :item, :isOver) = _visit;
    final request = entry.request;
    _stand.note.textContent = '';
    add(_stand.note, 'wish type-heading', describeWish(request, today: session.platform.clock.now()));
    add(_stand.note, 'wish-amount type-body', isOver ? t('request_error_decided') : describeAmount(_requests, request));
    _stand.draw(
      item,
      [
        if (!isOver) ...[
          (icon: 'check', label: t('approve'), isMain: true, choose: () => unawaited(_choose(isApproved: true))),
          (icon: 'close', label: t('decline'), isMain: false, choose: () => unawaited(_choose(isApproved: false))),
        ],
        (icon: 'info', label: t('open_details'), isMain: isOver, choose: _openTitle),
      ],
      [if (_requests.seasonsOf(request).isNotEmpty) _seasons(entry)],
    );
  }

  /// Those that were asked for, how long each is, and what is there of them already.
  Titles _seasons(RequestEntry entry) {
    final seasons = _requests.seasonsOf(entry.request);
    return Titles(
      t('requested_seasons'),
      [
        for (final season in seasons)
          BaseItemDto.of(name: '${nameSeason(season)} · ${plural('episode_count', season.childCount!)}'),
      ],
      strip: true,
      icons: [
        for (final season in seasons)
          switch (signFor(entry.report.seasons[season.indexNumber] ?? Standing.waiting)) {
            final sign? => signIcon(sign),
            null => null,
          },
      ],
    );
  }

  /// Everything can be done there as well, so Back leads out of both.
  void _openTitle() => app.title(session, _visit.item, back);

  Future<void> _choose({required bool isApproved}) async {
    _visit.isDeciding = true;
    final isDone = await _decide(_stand.page, _visit.entry, isApproved: isApproved);
    if (isDone && _stand.page.active) return back();
    _visit.isDeciding = false;
    _drawSoon();
  }
}
