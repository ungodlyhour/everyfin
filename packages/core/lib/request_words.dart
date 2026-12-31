import 'package:jellyfin_api/jellyfin_api.dart';

import 'arrival_words.dart';
import 'captions.dart';
import 'core.dart';
import 'format.dart';
import 'words.dart';

/// So much later or earlier the same day and month can only be one, so that the year goes without saying.
const _nearDays = 150;

/// Of requests that still count.
const _underWay = {RequestStatus.waiting, RequestStatus.approved, RequestStatus.failed};

String describeRefusal(Refusal reason) => switch (reason) {
  Refusal.invalidAddress => t('connect_error_invalid_address'),
  Refusal.unreachable => t('connect_error_unreachable'),
  Refusal.notSeerr => t('requests_error_not_seerr'),
  Refusal.notTrusted => t('connect_error_not_trusted'),
  Refusal.clockUnset => t('error_clock_unset'),
  Refusal.otherKind => t('requests_error_other_kind'),
  Refusal.notSetUp => t('connect_error_not_set_up'),
  Refusal.quickConnectOff => t('requests_password_off'),
  Refusal.quickConnectUnknown => t('requests_password_old'),
  Refusal.otherServer => t('requests_error_other_server'),
  Refusal.noJellyfin => t('requests_error_no_jellyfin'),
  Refusal.noAccount => t('requests_error_no_account'),
  Refusal.wrongPassword => t('password_wrong'),
  Refusal.signInOff => t('requests_error_sign_in_off'),
  Refusal.signInFailed => t('requests_error_sign_in'),
  Refusal.accountFailed => t('requests_error_account'),
  Refusal.needsRestart => t('requests_error_restart'),
  Refusal.signedOut => t('requests_error_signed_out'),
  Refusal.notOffered => t('requests_error_not_offered'),
  Refusal.notAllowed || Refusal.unclear => t('error_not_allowed'),
  Refusal.limitUsed => t('request_error_limit'),
  Refusal.blocked => t('request_blocked'),
  Refusal.taken => t('request_error_taken'),
  Refusal.nothingLeft => t('request_error_no_seasons'),
  Refusal.partlyTaken => t('request_error_partly_taken'),
  Refusal.decided => t('request_error_decided'),
  Refusal.gone => t('request_error_gone'),
  Refusal.noDetails => t('request_error_details'),
  Refusal.noList => t('request_error_list'),
  Refusal.noMatch => t('request_error_no_match'),
  Refusal.silent => t('request_error_silent'),
};

String describeFilter(RequestFilter filter) => switch (filter) {
  RequestFilter.waiting => t('waiting'),
  RequestFilter.all => t('all'),
  RequestFilter.own => t('yours'),
};

/// Null for someone without a limit.
String? describeAllowance(Allowance allowance, {required bool isSeries}) => switch (allowance) {
  Allowance(:final int limit, :final int left) => t('request_left', {
    'left': formatNumber(left),
    'what': _describeLimit(limit, isSeries: isSeries),
  }),
  _ => null,
};

String _describeLimit(int limit, {required bool isSeries}) =>
    isSeries ? plural('season_request_count', limit) : plural('film_request_count', limit);

/// What someone may ask for, in the settings: what is left of each limit, or that they can only look around. Whoever runs
/// the service also hears when its pictures have to come from outside.
Future<List<String>> describeRights(SeerrConnection seerr, Requests requests) async {
  final me = seerr.person!;
  final kinds = [
    ...const [OutsideKind.film, OutsideKind.series].where(me.canAsk),
  ];
  final prepared = seerr.prepare();
  final allowances = await Future.wait(kinds.map(requests.getAllowance));
  await prepared;
  return [
    if (kinds.isEmpty) t('requests_look_only'),
    for (final (index, kind) in kinds.indexed) ?_describeLeft(allowances[index], isSeries: kind == OutsideKind.series),
    if (me.canDecide && seerr.pictureWay == PictureWay.internet) t('requests_pictures_outside'),
  ];
}

/// Null for someone without a limit.
String? _describeLeft(Allowance allowance, {required bool isSeries}) =>
    switch ((describeAllowance(allowance, isSeries: isSeries), allowance.days)) {
      (final left?, final days?) => t('requests_counted', {'left': left, 'days': plural('days', days)}),
      (final left?, null) => '$left.',
      _ => null,
    };

/// Of seasons that were asked for, from what says most.
const askedStandings = [Standing.loading, Standing.waiting, Standing.approved, Standing.failed];

/// Seasons that stand the same. Without a [request] nobody asked for them here.
typedef _AskedSeasons = ({Standing standing, List<int> seasons, TitleRequest? request});

/// What became of the seasons that were asked for: one's own first, and then what says most.
List<_AskedSeasons> _findAsked(Report report, {required SeerrPerson me}) {
  bool isOwn(TitleRequest? request) => request?.askerId == me.id;
  TitleRequest? requestFor(int number) {
    final requests = report.requests.where(
      (request) => _underWay.contains(request.status) && request.seasons.contains(number),
    );
    return requests.where(isOwn).firstOrNull ?? requests.firstOrNull;
  }

  final asked = [
    for (final MapEntry(key: number, value: standing) in report.seasons.entries)
      if (askedStandings.contains(standing)) (number: number, standing: standing, request: requestFor(number)),
  ];
  return [
    for (final own in [true, false])
      for (final standing in askedStandings)
        if (asked.where((one) => one.standing == standing && isOwn(one.request) == own).toList() case final some
            when some.isNotEmpty)
          (
            standing: standing,
            seasons: [for (final one in some) one.number],
            // The newest, which is what the buttons are about as well.
            request: report.requests.where((request) => some.any((one) => one.request == request)).firstOrNull,
          ),
  ];
}

/// The sentence above the buttons, or two where that leaves out what someone would look for.
String describeStanding(
  OutsideTitle title, {
  required SeerrPerson me,
  required Allowance allowance,
  required bool canAsk,
  required DateTime today,
}) {
  final report = title.normal;
  final isSeries = title.item.type == BaseItemKind.series;
  String when(DateTime day) => describeWhen(day, today: today);
  final waiting = report.requests.where((request) => request.status == RequestStatus.waiting);
  final own = waiting.where((request) => request.askerId == me.id).firstOrNull;
  final release = title.item.premiereDay;
  final usedUp = canAsk && !allowance.allows(1) ? _describeUsedUp(allowance, isSeries: isSeries, today: today) : null;
  final comesOut = release != null && release.isAfter(today) ? {'date': formatDate(release)} : null;
  final asked = _findAsked(report, me: me);
  final endedAt = report.endedAt;
  final in4k = switch (title.in4k) {
    Report(endedAt: final ended?) => [t('in_4k'), describeImport(ended, now: today)].join(' · '),
    Report(standing: Standing.loading, :final download) => [
      t('in_4k'),
      describeDownload(download, what: countEpisodes(download), now: today),
    ].join(' · '),
    Report(:final standing) => standing.isUnderWay ? t('request_4k_requested') : null,
  };
  String describe(_AskedSeasons asked) => _describeSeasonsAsked(asked, title: title, me: me, today: today);
  return switch (report.standing) {
    _ when title.inLibrary != null => t('request_in_library'),
    Standing.there || Standing.partlyThere => [
      describeAbsence(title),
      ...asked.where((some) => some.request?.askerId == me.id).take(1).map(describe),
    ].join(' '),
    Standing.blocked => _join([t('request_blocked')]),
    Standing.approved when endedAt != null => describeImport(endedAt, now: today),
    _ when asked.length > 1 => asked.take(2).map(describe).join(' '),
    _ when asked.isNotEmpty => [
      describe(asked.single),
      if (asked.single.standing == Standing.failed && !me.canDecide) t('request_not_passed_on_detail'),
      ?in4k,
    ].join(' '),
    Standing.loading => [
      describeDownload(report.download, what: countEpisodes(report.download), now: today),
      ?in4k,
    ].join(' '),
    Standing.waiting when own != null => [
      t('request_own_waits', {'when': when(own.askedAt)}),
      ?in4k,
    ].join(' '),
    Standing.waiting when me.canDecide && waiting.isNotEmpty => _join([
      describeAsker(waiting.first, today: today),
      ?in4k,
    ]),
    Standing.waiting => [t('request_other_waits'), ?in4k].join(' '),
    Standing.failed => [t('request_not_passed_on'), if (!me.canDecide) t('request_not_passed_on_detail')].join(' '),
    Standing.approved => [_describeApproved(title, today: today), ?in4k].join(' '),
    Standing.declined => [
      t('request_declined', {
        'when': when(report.requests.firstWhere((request) => request.status == RequestStatus.declined).changedAt),
      }),
      ?usedUp,
    ].join(' '),
    Standing.free when usedUp != null => usedUp,
    Standing.free => _join([
      // Only the version in 4K can be there by now.
      title.isKept ? t('request_not_shared_4k') : t('not_in_library'),
      if (canAsk) ?describeAllowance(allowance, isSeries: isSeries),
      if (comesOut != null) t('comes_out_on', comesOut),
      ?in4k,
    ]),
  };
}

String _describeSeasonsAsked(
  _AskedSeasons asked, {
  required OutsideTitle title,
  required SeerrPerson me,
  required DateTime today,
}) {
  final OutsideTitle(:outlook, normal: Report(:download)) = title;
  final (:standing, :seasons, :request) = asked;
  final next = outlook.nextDay(today: today, seasons: seasons);
  final coming = download?.ofSeasons(seasons);
  final names = {'seasons': describeSeasons(seasons)};
  // Specials are several by themselves.
  final count = seasons.contains(specialsSeason) ? seasons.length + 1 : seasons.length;
  return switch ((standing, request)) {
    (Standing.loading, _) => describeDownload(
      coming,
      what: countEpisodes(coming, seasons: names['seasons']),
      now: today,
    ),
    (Standing.waiting, final request?) when request.askerId == me.id => t('request_seasons_wait', {
      ...names,
      'when': describeWhen(request.askedAt, today: today),
    }),
    // One of several people is enough, as in the question that they get.
    (Standing.waiting, final request?) when me.canDecide => t('request_seasons_by', {
      'seasons': describeSeasons(request.seasons),
      'name': request.askerName,
      'when': describeWhen(request.askedAt, today: today),
    }),
    (Standing.waiting, _) => t('request_seasons_other_waits', names),
    (Standing.failed, _) => plural('request_seasons_not_passed_on', count, names),
    _ when next != null => plural('request_seasons_approved_next', count, {
      ...names,
      'when': describeWhen(next, today: today),
    }),
    (_, final request?) when _isLongSince(request, today: today) => plural('request_seasons_approved_missing', count, {
      ...names,
      'when': describeWhen(request.changedAt, today: today),
    }),
    _ => plural('request_seasons_approved', count, names),
  };
}

/// What is known of a title that was approved and is not being downloaded.
String _describeApproved(OutsideTitle title, {required DateTime today}) {
  final OutsideTitle(:outlook, normal: Report(:requests)) = title;
  final next = outlook.nextDay(today: today);
  final request = requests.where((request) => request.status == RequestStatus.approved).firstOrNull;
  final isFilm = title.item.type == BaseItemKind.movie;
  return switch (next) {
    final DateTime next when !isFilm => t('request_approved_next', {'when': describeWhen(next, today: today)}),
    final DateTime next when outlook.homeDay == null => t('request_approved_out', {
      'when': describeWhen(next, today: today),
    }),
    final DateTime next => t('request_approved_at_home', {'when': describeWhen(next, today: today)}),
    null when outlook.isInCinemas(today) => t('request_approved_in_cinemas'),
    null when request != null && _isLongSince(request, today: today) => t('request_approved_missing', {
      'when': describeWhen(request.changedAt, today: today),
    }),
    null => t('request_approved'),
  };
}

/// Whether what was approved would have been found by now, if it were there.
bool _isLongSince(TitleRequest request, {required DateTime today}) => today.difference(request.changedAt) > searchTime;

/// Why this person does not find a title that is there by the word of the service.
String describeAbsence(OutsideTitle title) => switch ((title.normal.serverId, canBeKept: title.canBeKept)) {
  (null, canBeKept: false) => t('request_arrived'),
  (null, canBeKept: true) => t('request_arrived_maybe'),
  (_, canBeKept: false) => t('request_no_longer_there'),
  (_, canBeKept: true) => t('request_not_shared'),
};

/// Short texts, one after another.
String _join(List<String> texts) => [for (final text in texts) text.endsWith('.') ? text : '$text.'].join(' ');

String _describeUsedUp(Allowance allowance, {required bool isSeries, required DateTime today}) {
  final what = {'what': _describeLimit(allowance.limit!, isSeries: isSeries)};
  return switch (allowance.nextOn) {
    final DateTime next => t('request_used_until', {...what, 'when': describeWhen(next, today: today)}),
    null => t('request_used_for_good', what),
  };
}

/// Who would like what, and since when.
String describeWish(TitleRequest request, {required DateTime today}) {
  final TitleRequest(:askedAt, :seasons) = request;
  final values = {'name': _nameAsker(request), 'when': describeWhen(askedAt, today: today)};
  return seasons.isEmpty
      ? t('request_wish', values)
      : t('request_wish_seasons', {...values, 'seasons': describeSeasons(seasons)});
}

/// What is about to come with it, and how to reach whoever asked.
String describeAmount(Requests requests, TitleRequest request) => [
  if (requests.episodesOf(request) case final int count) plural('episode_count', count),
  if (request.is4k) t('in_4k'),
  ?request.askerMail,
].join(' · ');

/// An older plugin keeps names back, and the service has none for someone who has left.
String _nameAsker(TitleRequest request) => request.askerName.isEmpty ? t('someone') : request.askerName;

/// Who asked, and when. As [isShort] it leaves out what they did, where that stands above it.
String describeAsker(TitleRequest request, {required DateTime today, bool isShort = false}) {
  final values = {'name': _nameAsker(request), 'when': describeWhen(request.askedAt, today: today)};
  return isShort ? t('request_by_short', values) : t('request_by', values);
}

/// What was asked for, below its name in a list of requests. [card] is null as long as nobody knows the title.
String describeRequested(Requests requests, TitleRequest request, BaseItemDto? card) => [
  if (request.seasons.isEmpty) ?card?.years else describeSeasons(request.seasons),
  if (requests.episodesOf(request) case final count?) plural('episode_count', count),
  if (request.is4k) t('in_4k'),
].join(' · ');

/// Who asked, and when. Nobody needs their own name in the list of [filter] that only has theirs.
String describeRequester(TitleRequest request, RequestFilter filter, {required DateTime today, bool isShort = false}) =>
    filter == RequestFilter.own
    ? t('request_own', {'when': describeWhen(request.askedAt, today: today)})
    : describeAsker(request, today: today, isShort: isShort);

/// How it stands with a request in a list of them, which knows more than a card. What is [coming] stands for its download,
/// and it comes out on the [nextDay]. [standing] is null as long as nobody knows.
String describeRequest(
  Standing? standing, {
  required List<String> coming,
  required DateTime? nextDay,
  required DateTime today,
}) => switch (standing) {
  Standing.waiting => t('waiting_for_approval'),
  Standing.approved => [
    t('requests_approved'),
    if (nextDay != null) t('out_when', {'when': describeWhen(nextDay, today: today)}),
  ].join(' · '),
  Standing.loading => coming.join(' · '),
  Standing.partlyThere => t('partly_there'),
  Standing.there => t('arrived'),
  Standing.declined => t('declined'),
  Standing.failed => t('not_passed_on'),
  Standing.free || Standing.blocked || null => '',
};

/// The message about what has arrived, and where to find it: among the requests [isOnHome], or on Discover.
({String title, String text}) describeNews(
  List<RequestArrival> arrivals, {
  required bool isOnHome,
  required DateTime today,
}) {
  if (arrivals.length > 1) {
    return (
      title: plural('requests_arrived', arrivals.length),
      text: isOnHome ? t('arrivals_where_home') : t('arrivals_where_discover'),
    );
  }

  final (:request, :item) = arrivals.single;
  final day = request.askedAt.toLocal();
  final when = switch (daysBetween(today, day)) {
    >= -6 && <= -2 => t('when_on', {'date': t('weekday_${day.weekday}')}),
    _ => describeWhen(day, today: today),
  };
  return (
    title: t('arrival_of_request', {'name': item.name ?? ''}),
    text: [
      t('arrival_requested', {'when': when}),
      isOnHome ? t('arrival_where_home') : t('arrival_where_discover'),
    ].join('\n'),
  );
}

/// Such as `today`, `yesterday` or `on 12 December`, within a sentence.
String describeWhen(DateTime day, {required DateTime today}) {
  final local = day.toLocal();
  return switch (daysBetween(today, local)) {
    -1 => t('when_yesterday'),
    0 => t('when_today'),
    1 => t('when_tomorrow'),
    > -_nearDays && < _nearDays => t('when_on', {'date': formatNearDate(local)}),
    _ => t('when_on', {'date': formatDate(local)}),
  };
}

/// Such as `Season 4` or `Seasons 1–3, 5`.
String describeSeasons(List<int> numbers) {
  final seasons = [...numbers.where((number) => number > 0)]..sort();
  final runs = <(int first, int last)>[];
  for (final number in seasons) {
    if (runs.lastOrNull case (final first, final last) when last == number - 1) {
      runs.last = (first, number);
    } else {
      runs.add((number, number));
    }
  }
  return [
    if (seasons.length == 1) t('season_named', {'number': seasons.single}),
    if (seasons.length > 1)
      t('seasons_named', {
        'numbers': [for (final (first, last) in runs) first == last ? '$first' : '$first–$last'].join(', '),
      }),
    if (numbers.contains(0)) t('specials'),
  ].join(', ');
}

/// The name of a season from outside, with its number where that says nothing about it.
String nameSeason(BaseItemDto season) {
  final BaseItemDto(indexNumber: number, :name) = season;
  final saysWhich = number == specialsSeason || RegExp('(?<!\\d)$number(?!\\d)').hasMatch(name ?? '');
  return saysWhich
      ? name ?? t('specials')
      : [
          describeSeasons([number!]),
          ?name,
        ].join(' · ');
}

/// What a card says about it. Null where there is nothing to say.
String? describeProgress(Standing standing) => switch (standing) {
  Standing.waiting => t('requested'),
  Standing.approved => t('requests_approved'),
  Standing.loading => t('on_its_way'),
  Standing.partlyThere => t('partly_there'),
  _ => null,
};

/// The same for a season that cannot be asked for.
String describeSeason(Standing standing, {bool isKept = false}) => switch (standing) {
  _ when isKept => t('not_shared'),
  Standing.there => t('in_library'),
  Standing.failed => t('not_passed_on'),
  _ => describeProgress(standing) ?? '',
};

String? describeSuggestion(SuggestionReason? reason) => switch (reason) {
  (kind: ShelfKind.becauseWatched, :final name) => t('suggested_watched', {'name': name}),
  (kind: ShelfKind.becauseLiked, :final name) => t('suggested_liked', {'name': name}),
  (kind: ShelfKind.directedBy, :final name) => t('directed_by', {'names': name}),
  (kind: ShelfKind.starring, :final name) => t('starring', {'name': name}),
  _ => null,
};

/// Below a card: how it stands with it, and the year.
Caption captionOutside(Requests requests, BaseItemDto item) =>
    _caption(nameOutside(item), _describeCard(requests, item));

/// Of what is there it claims nothing before it is known whether this person sees it.
List<String> _describeCard(Requests requests, BaseItemDto item) {
  final Report(:standing, :serverId, :download) = requests.reportOf(item);
  return switch (requests.isKept(item)) {
    // A card has no room for more.
    true => [t('not_shared')],
    false when standing == Standing.loading => captionComing(download, now: requests.now()),
    false => [?describeProgress(standing), ?item.years],
    null => [if (serverId == null) t('arrived'), ?item.years],
  };
}

/// The same for what someone asked for, which can have an end.
Caption captionOwn(Requests requests, BaseItemDto item, RequestEntry entry) =>
    _caption(_nameAsked(requests, item), switch (entry.standing) {
      _ when requests.isRequestKept(entry) ?? false => [t('not_shared')],
      Standing.loading => [if (entry.request.is4k) t('in_4k'), ...captionComing(entry.download, now: requests.now())],
      Standing.approved when requests.nextDayOf(entry.request) != null => [
        t('out_when_alone', {'when': describeWhen(requests.nextDayOf(entry.request)!, today: requests.now())}),
        if (entry.request.is4k) t('in_4k'),
      ],
      final standing => [
        ?switch (standing) {
          Standing.there => t('arrived'),
          Standing.declined => t('declined'),
          Standing.failed => t('not_passed_on'),
          _ => describeProgress(standing),
        },
        if (entry.request.is4k) t('in_4k') else ?item.years,
      ],
    });

/// Who would like it, for whoever decides.
Caption captionWaiting(Requests requests, BaseItemDto item, RequestEntry entry) {
  final TitleRequest(:seasons, :is4k) = entry.request;
  return _caption(_nameAsked(requests, item), [
    _nameAsker(entry.request),
    // Below a card is only room for one of them, and the episodes say how much it is.
    if (requests.episodesOf(entry.request) case final int count)
      plural('episode_count', count)
    else if (seasons.isNotEmpty)
      plural('season_count', seasons.length),
    if (is4k) t('in_4k'),
  ]);
}

/// One that is only known by its number has no name.
String nameOutside(BaseItemDto item) => switch (item.name) {
  final String name when name.isNotEmpty => name,
  _ => t('title_unknown'),
};

/// The same for one that comes from a request. Its name can still be on its way.
String _nameAsked(Requests requests, BaseItemDto item) =>
    requests.cards[item.outside!] == null ? '' : nameOutside(item);

Caption _caption(String name, List<String> facts) => (title: name, detail: facts.isEmpty ? null : facts.join(' · '));
