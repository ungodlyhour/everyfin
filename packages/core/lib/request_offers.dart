import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'request_words.dart';
import 'season_ticks.dart';
import 'words.dart';

const _openStandings = {Standing.free, Standing.declined};

enum OfferKind {
  takeBack,
  approve,
  decline,

  /// Asks which of the two.
  decide,
  request,
  request4k,
  retry,
}

/// Something that somebody can do about a title outside, or about more of one that is here.
class RequestOffer {
  const RequestOffer(this.kind, this.label, {this.isMain = false, this.request, this.ticked = const []});

  final OfferKind kind;
  final String label;

  /// What one probably wants.
  final bool isMain;

  /// The one it is about. Null for asking.
  final TitleRequest? request;

  /// See [RequestOffers.questionFor].
  final List<int> ticked;
}

/// Something to ask before anything happens, with its answers.
typedef Question<T> = ({String title, String? detail, List<(String label, T value)> answers});

/// What there is to ask before a title is requested.
sealed class RequestQuestion {
  const RequestQuestion();
}

class NothingToAsk extends RequestQuestion {
  const NothingToAsk(this.answer);

  final SeasonAnswer answer;
}

/// One with a few answers. Null is a no.
class AskToConfirm extends RequestQuestion {
  const AskToConfirm(this.question);

  final Question<SeasonAnswer?> question;
}

class AskForSeasons extends RequestQuestion {
  const AskForSeasons(this.ticks);

  final SeasonTicks ticks;
}

/// What somebody can do about a title with these facts.
class RequestOffers {
  const RequestOffers(this._requests, this._facts);

  final Requests _requests;
  final OutsideFacts _facts;

  OutsideTitle get _title => _facts.title;

  bool get _isSeries => _title.item.type == BaseItemKind.series;

  /// On the page of a title outside, and in the menu of its card. Once it is in the library, that is up to our own page.
  List<RequestOffer> get ofTitle {
    if (_title.inLibrary != null) {
      return const [];
    }

    final report = _title.normal;
    final failed = report.standing == Standing.failed ? _findFailed(report) : null;
    return [
      if (_own case final own?) RequestOffer(OfferKind.takeBack, t('take_back'), request: own),
      ...decisions,
      if (_canRequest(is4k: false))
        RequestOffer(OfferKind.request, switch (report.standing) {
          _ when _isSeries => t('request_seasons'),
          Standing.declined => t('request_again'),
          _ => t('request'),
        }, isMain: true)
      else if (_canRequest(is4k: true))
        _offer4k(isMain: _openStandings.contains(report.standing)),
      if (failed != null) RequestOffer(OfferKind.retry, t('try_again'), request: failed),
    ];
  }

  /// What is left to do about a film or series of ours, in the menu of its page: a yes or no to what someone asked for,
  /// all of it in 4K, and what became of requests for more of it.
  List<RequestOffer> get ofOwnPage {
    final failed = _findFailed(_title.normal) ?? _findFailed(_title.in4k);
    return [
      ...decisions,
      if (_canRequest(is4k: true)) _offer4k(),
      if (_own case final own?) RequestOffer(OfferKind.takeBack, t('request_take_back'), request: own),
      if (failed != null) RequestOffer(OfferKind.retry, t('request_retry'), request: failed),
    ];
  }

  RequestOffer _offer4k({bool isMain = false}) =>
      RequestOffer(OfferKind.request4k, _isSeries ? t('request_seasons_4k') : t('request_in_4k'), isMain: isMain);

  /// For the end of the seasons we have: how many more can be asked for, or else how it stands with those that were. The
  /// standing is null for the former.
  (RequestOffer, Standing?)? get moreSeasons {
    final open = findObstacle() == null ? _title.openSeasons(is4k: false) : const <int>[];
    if (open.isNotEmpty) {
      final count = open.where((number) => number != specialsSeason).length;
      return (RequestOffer(OfferKind.request, count == 0 ? t('specials') : plural('more_seasons', count)), null);
    }

    final standings = {for (final season in _title.seasons) season: _title.normal.seasons[season.indexNumber]};
    final standing = askedStandings.where(standings.containsValue).firstOrNull;
    if (standing == null) {
      return null;
    }

    final asked = [
      for (final MapEntry(key: season, :value) in standings.entries)
        if (value == standing) season,
    ];
    final numbers = [for (final season in asked) season.indexNumber!];
    final undecided = _facts.me.canDecide ? _findUndecided(_title.normal, season: numbers.first) : null;
    final own = _requests.ownWaiting(_title.normal);
    final (kind, request) = switch (standing) {
      Standing.waiting when undecided != null => (OfferKind.decide, undecided),
      Standing.waiting when own != null => (OfferKind.takeBack, own),
      _ => (OfferKind.request, null),
    };
    final name = asked.length == 1 ? nameSeason(asked.single) : describeSeasons(numbers);
    return (
      RequestOffer(kind, '$name · ${describeSeason(standing)}', request: request, ticked: [numbers.first]),
      standing,
    );
  }

  /// What waits for a yes or no, or for one about a [season]. Of several the newest, which is what the page is about as
  /// well.
  static TitleRequest? _findUndecided(Report report, {int? season}) => report.requests
      .where(
        (request) => request.status == RequestStatus.waiting && (season == null || request.seasons.contains(season)),
      )
      .firstOrNull;

  /// What whoever decides can say to what waits, in any quality.
  List<RequestOffer> get decisions {
    final waiting = _findUndecided(_title.normal) ?? _findUndecided(_title.in4k);
    if (waiting == null || !_facts.me.canDecide) {
      return const [];
    }

    // It says which part of the title it is about, because that may be less than there is of it.
    String label(String answer) => [
      answer,
      if (waiting.seasons.isNotEmpty) describeSeasons(waiting.seasons),
      if (waiting.is4k) t('in_4k'),
    ].join(' · ');
    return [
      RequestOffer(OfferKind.approve, label(t('approve')), isMain: true, request: waiting),
      // For their own, taking it back is the same.
      if (waiting.id != _own?.id) RequestOffer(OfferKind.decline, label(t('decline')), request: waiting),
    ];
  }

  /// What this person can still take back, in any quality.
  TitleRequest? get _own => _requests.ownWaiting(_title.normal) ?? _requests.ownWaiting(_title.in4k);

  /// What could not be passed on and did not come in another way since, for whoever can try again.
  TitleRequest? _findFailed(Report report) {
    bool isMissing(TitleRequest request) =>
        report.standing == Standing.failed ||
        request.seasons.any((number) => report.seasons[number] == Standing.failed);
    return _facts.me.canDecide
        ? report.requests.where((request) => request.status == RequestStatus.failed && isMissing(request)).firstOrNull
        : null;
  }

  bool _canRequest({required bool is4k}) {
    final isOpen = _isSeries
        ? _title.openSeasons(is4k: is4k).isNotEmpty
        : _openStandings.contains(_title.report(is4k: is4k).standing);
    return isOpen && _facts.allowance.allows(1) && findObstacle(is4k: is4k) == null;
  }

  /// Why this person can ask for none of it. Null when they can.
  String? findObstacle({bool is4k = false}) => switch (_title.normal) {
    _ when !_requests.canAsk(_title.item, is4k: is4k) => t('error_not_allowed'),
    Report(standing: Standing.blocked) => t('request_blocked'),
    Report(isThere: true, serverId: _?) when _title.inLibrary == null && _title.openSeasons(is4k: is4k).isEmpty =>
      describeAbsence(_title),
    _ => null,
  };

  /// Whether what is asked for with [is4k] is only wanted that way, which is all that some people may ask for.
  bool isOnlyIn4k({required bool is4k}) =>
      is4k || !_requests.canAsk(_title.item) && _requests.canAsk(_title.item, is4k: true);

  /// What has to be asked first. For a series that is about the seasons in [ticked] first. With [is4k] it is only wanted
  /// that way.
  RequestQuestion questionFor({List<int> ticked = const [], required bool is4k}) =>
      _isSeries ? _askSeasons(ticked: ticked, is4k: is4k) : _askFilm(is4k: is4k);

  /// Only asks when there is something to choose, or when a slip could not be taken back.
  RequestQuestion _askFilm({required bool is4k}) {
    final isAgain = _title.report(is4k: is4k).standing == Standing.declined;
    final canAsk4k =
        !isAgain && _openStandings.contains(_title.in4k.standing) && _requests.canAsk(_title.item, is4k: true);
    final choices = [if (!is4k) false, if (is4k || canAsk4k) true];
    if (!isAgain && choices.length == 1 && !_facts.me.isApprovedAtOnce(OutsideKind.film, is4k: is4k)) {
      return NothingToAsk((seasons: const [], is4k: is4k));
    }

    final name = {'name': _title.item.name ?? ''};
    return _confirm(
      isAgain ? t('request_again_question', name) : t('request_question', name),
      kind: OutsideKind.film,
      choices: choices,
    );
  }

  RequestQuestion _askSeasons({required List<int> ticked, required bool is4k}) {
    final (title: _, :me, :allowance) = _facts;
    final open = _title.openSeasons(is4k: is4k);
    if (open.isNotEmpty && !_requests.takesSingleSeasons) {
      final regular = [...open.where((number) => number > 0)];
      return _confirmWhole(regular.isEmpty ? open : regular, is4k: is4k);
    }

    final canAsk4k = !is4k && _requests.canAsk(_title.item, is4k: true);
    final open4k = _title.openSeasons(is4k: true);
    final isOnlyChoice =
        open.length == 1 &&
        open.toSet().containsAll(ticked) &&
        allowance.allows(1) &&
        (!canAsk4k || open4k.length == 1 && open4k.single == open.single);
    return isOnlyChoice
        ? _confirm(_describeWish(open), kind: OutsideKind.series, choices: [is4k, if (canAsk4k) true], seasons: open)
        : AskForSeasons(
            SeasonTicks(
              title: _title,
              me: me,
              allowance: allowance,
              now: _requests.now,
              ticked: ticked,
              is4k: is4k,
              canAsk4k: canAsk4k,
            ),
          );
  }

  String _describeWish(List<int> seasons) =>
      t('request_question_seasons', {'seasons': describeSeasons(seasons), 'name': _title.item.name ?? ''});

  /// The [choices] are whether it is in 4K.
  RequestQuestion _confirm(
    String title, {
    required OutsideKind kind,
    required List<bool> choices,
    List<int> seasons = const [],
  }) {
    final areAtOnce = {for (final is4k in choices) _facts.me.isApprovedAtOnce(kind, is4k: is4k)};
    return AskToConfirm((
      title: title,
      // Where that depends on the quality, only the message afterwards can tell.
      detail: areAtOnce.length > 1
          ? null
          : areAtOnce.single
          ? t('request_right_away')
          : t('request_needs_approval'),
      answers: [
        for (final is4k in choices) (_nameRequest(is4k: is4k), (seasons: seasons, is4k: is4k)),
        (t('cancel'), null),
      ],
    ));
  }

  /// For a server that takes only all [seasons] at once.
  RequestQuestion _confirmWhole(List<int> seasons, {required bool is4k}) {
    final isAllowed = _facts.allowance.allows(seasons.length);
    return AskToConfirm((
      title: _describeWish(seasons),
      detail: isAllowed
          ? t('request_whole_series')
          : t('request_whole_too_many', {
              'seasons': plural('season_count', seasons.length),
              'left': formatNumber(_facts.allowance.left!),
            }),
      answers: [
        if (isAllowed) (_nameRequest(is4k: is4k), (seasons: seasons, is4k: is4k)),
        (t('cancel'), null),
      ],
    ));
  }

  static String _nameRequest({required bool is4k}) => is4k ? t('request_in_4k') : t('request');

  /// What to say once it was asked for.
  String describeDone(SeasonAnswer answer) => _facts.me.isApprovedAtOnce(_title.item.outside!.kind, is4k: answer.is4k)
      ? t('request_done_now')
      : t('request_done_waits');
}

Question<bool> askToTakeBack(BaseItemDto item, TitleRequest request) => (
  title: t('request_take_back_question', {'name': item.name ?? ''}),
  detail: request.seasons.isEmpty ? null : describeSeasons(request.seasons),
  answers: [(t('keep'), false), (t('take_back'), true)],
);

/// About a request that waits, for whoever decides.
Question<bool> askToDecide(BaseItemDto item, TitleRequest request, {required DateTime today}) => (
  title: [nameOutside(item), if (request.is4k) t('in_4k')].join(' · '),
  detail: describeWish(request, today: today),
  answers: [(t('approve'), true), (t('decline'), false)],
);
