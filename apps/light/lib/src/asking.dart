part of 'pages.dart';

String _offerIcon(OfferKind kind) => switch (kind) {
  OfferKind.takeBack || OfferKind.decline => 'close',
  OfferKind.approve || OfferKind.decide => 'check',
  OfferKind.request || OfferKind.request4k => 'add',
  OfferKind.retry => 'refresh',
};

/// What somebody does about a title with these facts, over the [page] that it is on.
class _Asking {
  _Asking(this.page, this.facts);

  final Page page;
  final OutsideFacts facts;

  Requests get _requests => page.app.session!.outside.requests;
  RequestOffers get offers => RequestOffers(_requests, facts);

  List<MenuChoice> choicesOf(List<RequestOffer> offers) => [
    for (final offer in offers) (icon: _offerIcon(offer.kind), label: offer.label, choose: () => take(offer)),
  ];

  void take(RequestOffer offer) {
    final RequestOffer(:kind, :request, :ticked) = offer;
    final item = facts.title.item;
    RequestEntry entry() => (request: request!, report: facts.title.report(is4k: request.is4k));
    switch (kind) {
      case OfferKind.takeBack:
        _takeBack(page, item, request!);
      case OfferKind.approve:
        unawaited(_decide(page, entry(), isApproved: true));
      case OfferKind.decline:
        unawaited(_decide(page, entry(), isApproved: false));
      case OfferKind.decide:
        _decideOn(page, item, entry());
      case OfferKind.request:
        unawaited(ask(ticked: ticked));
      case OfferKind.request4k:
        unawaited(ask(is4k: true));
      case OfferKind.retry:
        unawaited(_attempt(page, () => _requests.retry(request!), done: t('request_done_now')));
    }
  }

  /// Asks what has to be asked, and then for the title. For a series that is about the seasons in [ticked] first. With
  /// [is4k] it is only wanted that way, which is all that some people may ask for.
  Future<void> ask({List<int> ticked = const [], bool is4k = false}) async {
    final isOnly4k = offers.isOnlyIn4k(is4k: is4k);
    if (offers.findObstacle(is4k: isOnly4k) case final obstacle?) {
      page.app.toasts.show(obstacle);
      return;
    }

    if (facts.title.isMatched) return _question(ticked: ticked, is4k: isOnly4k);

    var matches = const <SeriesMatch>[];
    final areKnown = await _attempt(page, () async => matches = await _requests.getMatches(facts.title));
    if (areKnown) _choose(matches, (match) => _question(ticked: ticked, is4k: isOnly4k, match: match));
  }

  /// Which series is meant, where the service could not tell by itself.
  void _choose(List<SeriesMatch> matches, void Function(SeriesMatch) onChoice) {
    final form = _choices(page, t('request_which_series'), style: 'of-requests');
    for (final match in matches) {
      final button = form.button('', () {
        form.page.back();
        onChoice(match);
      });
      final words = add(button, 'option-words');
      add(words, 'option-label', match.name);
      final detail = match.year == null ? match.overview : [match.year, ?match.overview].join(' · ');
      if (detail != null) add(words, 'option-detail type-small', detail);
    }
  }

  void _question({required List<int> ticked, required bool is4k, SeriesMatch? match}) {
    void send(SeasonAnswer answer) => unawaited(
      _attempt(
        page,
        () => _requests.ask(facts.title, is4k: answer.is4k, seasons: answer.seasons, match: match),
        done: offers.describeDone(answer),
      ),
    );

    switch (offers.questionFor(ticked: ticked, is4k: is4k)) {
      case NothingToAsk(:final answer):
        send(answer);
      case AskToConfirm(:final question):
        _askAbout(page, question, (answer) => answer == null ? null : send(answer));
      case AskForSeasons(:final ticks):
        _SeasonWindow(page, ticks, send).open();
    }
  }
}

void _takeBack(Page page, BaseItemDto item, TitleRequest request) =>
    _askAbout(page, askToTakeBack(item, request), (isSure) {
      if (!isSure) return;
      final requests = page.app.session!.outside.requests;
      unawaited(_attempt(page, () => requests.withdraw(request), done: t('taken_back')));
    });

/// Says yes or no to [entry]. Returns whether nothing is left to do about it: it is settled, by whomever, or it goes on
/// by itself after someone did not wait for it.
Future<bool> _decide(Page page, RequestEntry entry, {required bool isApproved}) async {
  final requests = page.app.session!.outside.requests;
  var isRunning = true;
  await _attempt(
    page,
    () => requests.decide(entry, isApproved: isApproved).whenComplete(() => isRunning = false),
    done: isApproved ? t('requests_approved') : t('declined'),
  );
  return isRunning || requests.isSettled(entry.request);
}

/// The question about a request that waits, for whoever decides, where everything about [item] is on the page already.
void _decideOn(Page page, BaseItemDto item, RequestEntry entry) => _askAbout(
  page,
  askToDecide(item, entry.request, today: page.app.platform.clock.now()),
  (isApproved) => unawaited(_decide(page, entry, isApproved: isApproved)),
);
