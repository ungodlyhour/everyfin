import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/dialog.dart';
import '../../components/option_menu.dart';
import '../../components/question.dart';
import '../../components/request_mark.dart';
import '../../components/toasts.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import '../attempt.dart';
import '../item_menu.dart';
import '../open_item.dart';
import '../play_item.dart';
import 'request_screen.dart';
import 'season_choice.dart';

const _openStandings = {Standing.free, Standing.declined};

/// What there is to say about a film or series outside to someone, and how much more of its kind they may ask for.
typedef OutsideFacts = ({OutsideTitle title, SeerrPerson me, Allowance allowance});

/// See [Requests.getTitle] for what is [shown].
Future<OutsideFacts> loadOutside(BuildContext context, BaseItemDto item, {OutsideTitle? shown}) async {
  final session = SessionScope.of(context);
  final asked = session.requests.getAllowance(item.outside!.kind);
  final OutsideTitle title;
  final Allowance allowance;
  try {
    title = await session.requests.getTitle(item, shown: shown);
  } finally {
    // Also finish the other half of a failed refresh before trying again.
    allowance = await asked;
  }
  return _complete(session, title, allowance);
}

/// The same for a film or series of ours. Null when there can be nothing more to ask for.
Future<OutsideFacts?> loadOwn(BuildContext context, BaseItemDto ours) async {
  final session = SessionScope.of(context);
  Future<Allowance> ask(OutsideKind kind) => session.requests.getAllowance(kind);
  // For most films there is nothing to ask for, so those wait for their title first.
  final asked = ours.type == BaseItemKind.series ? ask(OutsideKind.series) : null;
  final title = await session.requests.getOutside(ours);
  return title == null ? null : _complete(session, title, await (asked ?? ask(OutsideKind.film)));
}

OutsideFacts _complete(Session session, OutsideTitle title, Allowance allowance) => switch (session.seerr.person) {
  final me? => (title: title, me: me, allowance: allowance),
  // Signed out meanwhile.
  null => throw const SeerrRefused(Refusal.signedOut),
};

/// The screen is held, so that nothing is asked for twice. Back ends the wait and not the act, whose message still
/// comes. Returns whether it worked.
Future<bool> _hold(BuildContext context, Future<void> Function() act, {String? done}) =>
    holdWhile(context, attempt(context, act, done: done), onBack: () => false);

/// Opens the trailer of a title outside, for someone who may play anything.
VoidCallback? outsideTrailer(BuildContext context, BaseItemDto item) =>
    SessionScope.of(context).profile.canPlayMedia ? trailerElsewhere(context, item) : null;

/// What someone can do about a title outside, on its page and in the menu of its card. Once it is in the library, that is
/// up to our own page.
List<ItemAction> outsideActions(BuildContext context, OutsideFacts facts) {
  final (:title, :me, allowance: _) = facts;
  final item = title.item;
  final trailer = outsideTrailer(context, item);
  final watchTrailer = [
    if (trailer != null) ItemAction(label: t('trailer'), icon: AppIcons.trailer, onSelect: trailer),
  ];
  if (title.inLibrary != null) {
    return watchTrailer;
  }

  final report = title.normal;
  final own = _findOwn(context, title);
  final failed = report.standing == Standing.failed ? _findFailed(report, me: me) : null;
  return [
    if (own != null)
      ItemAction(label: t('take_back'), icon: AppIcons.close, onSelect: () => takeBack(context, item, own)),
    ..._decisions(context, facts),
    if (_canRequest(context, facts, is4k: false))
      ItemAction(
        label: switch (report.standing) {
          _ when item.type == BaseItemKind.series => t('request_seasons'),
          Standing.declined => t('request_again'),
          _ => t('request'),
        },
        icon: AppIcons.add,
        isMain: true,
        onSelect: () => requestTitle(context, facts),
      )
    else if (_canRequest(context, facts, is4k: true))
      _request4k(context, facts, isMain: _openStandings.contains(report.standing)),
    if (failed != null)
      ItemAction(label: t('try_again'), icon: AppIcons.refresh, onSelect: () => _retry(context, failed)),
    ...watchTrailer,
  ];
}

/// What is left to do about a film or series of ours, in the menu of its page: a yes or no to what someone asked for, all
/// of it in 4K, and what became of requests for more of it.
List<ItemAction> ownPageActions(BuildContext context, OutsideFacts facts) {
  final (:title, :me, allowance: _) = facts;
  final waiting = _findOwn(context, title);
  final failed = _findFailed(title.normal, me: me) ?? _findFailed(title.in4k, me: me);
  return [
    ..._decisions(context, facts),
    if (_canRequest(context, facts, is4k: true)) _request4k(context, facts),
    if (waiting != null)
      ItemAction(
        label: t('request_take_back'),
        icon: AppIcons.close,
        onSelect: () => takeBack(context, title.item, waiting),
      ),
    if (failed != null)
      ItemAction(label: t('request_retry'), icon: AppIcons.refresh, onSelect: () => _retry(context, failed)),
  ];
}

ItemAction _request4k(BuildContext context, OutsideFacts facts, {bool isMain = false}) => ItemAction(
  label: t(facts.title.item.type == BaseItemKind.series ? 'request_seasons_4k' : 'request_in_4k'),
  icon: AppIcons.add,
  isMain: isMain,
  onSelect: () => requestTitle(context, facts, is4k: true),
);

/// For the end of the seasons we have: how many more can be asked for, or else how it stands with those that were.
ItemAction? moreSeasons(BuildContext context, OutsideFacts facts) {
  final title = facts.title;
  final open = _findObstacle(context, title) == null ? title.openSeasons(is4k: false) : const <int>[];
  if (open.isNotEmpty) {
    final count = open.where((number) => number != specialsSeason).length;
    return ItemAction(
      label: count == 0 ? t('specials') : plural('more_seasons', count),
      icon: AppIcons.add,
      onSelect: () => requestTitle(context, facts),
    );
  }

  final standings = {for (final season in title.seasons) season: title.normal.seasons[season.indexNumber]};
  final standing = askedStandings.where(standings.containsValue).firstOrNull;
  if (standing == null) {
    return null;
  }

  final asked = [
    for (final MapEntry(key: season, :value) in standings.entries)
      if (value == standing) season,
  ];
  final numbers = [for (final season in asked) season.indexNumber!];
  final undecided = facts.me.canDecide ? _findUndecided(title.normal, season: numbers.first) : null;
  final own = SessionScope.of(context).requests.ownWaiting(title.normal);
  return ItemAction(
    label: '${asked.length == 1 ? nameSeason(asked.single) : describeSeasons(numbers)} · ${describeSeason(standing)}',
    icon: signOf(standing)?.icon ?? AppIcons.error,
    onSelect: () => switch (standing) {
      Standing.waiting when undecided != null => decideOn(context, title.item, undecided),
      Standing.waiting when own != null => takeBack(context, title.item, own),
      _ => requestTitle(context, facts, ticked: [numbers.first]),
    },
  );
}

/// What waits for a yes or no, or for one about a [season]. Of several the newest, which is what the page is about as
/// well.
RequestEntry? _findUndecided(Report report, {int? season}) => [
  for (final request in report.requests)
    if (request.status == RequestStatus.waiting && (season == null || request.seasons.contains(season)))
      (request: request, report: report),
].firstOrNull;

/// What whoever decides can say to what waits, in any quality.
List<ItemAction> _decisions(BuildContext context, OutsideFacts facts) {
  final (:title, :me, allowance: _) = facts;
  final entry = _findUndecided(title.normal) ?? _findUndecided(title.in4k);
  if (entry == null || !me.canDecide) {
    return const [];
  }

  return [
    _decision(context, entry, isApproved: true),
    // For their own, taking it back is the same.
    if (entry.request.id != _findOwn(context, title)?.id) _decision(context, entry, isApproved: false),
  ];
}

/// Says which part of the title it is about, because that may be less than there is of it.
ItemAction _decision(BuildContext context, RequestEntry entry, {required bool isApproved}) {
  final TitleRequest(:seasons, :is4k) = entry.request;
  return ItemAction(
    label: [
      t(isApproved ? 'approve' : 'decline'),
      if (seasons.isNotEmpty) describeSeasons(seasons),
      if (is4k) t('in_4k'),
    ].join(' · '),
    icon: isApproved ? AppIcons.check : AppIcons.close,
    isMain: isApproved,
    onSelect: () => decide(context, entry, isApproved: isApproved),
  );
}

/// Says yes or no to [entry]. Returns whether nothing is left to do about it: it is settled, by whomever, or it goes on by
/// itself after someone did not wait for it.
Future<bool> decide(BuildContext context, RequestEntry entry, {required bool isApproved}) async {
  final requests = SessionScope.of(context).requests;
  var isRunning = true;
  await _hold(
    context,
    () => requests.decide(entry, isApproved: isApproved).whenComplete(() => isRunning = false),
    done: t(isApproved ? 'requests_approved' : 'declined'),
  );
  return isRunning || requests.isSettled(entry.request);
}

/// The page about a request that waits, for whoever decides. It opens once there is a name to ask about.
Future<void> openRequest(BuildContext context, BaseItemDto item, RequestEntry entry) async {
  var named = item;
  if (item.name == null) {
    final cards = SessionScope.of(context).requests.cards;
    final isKnown = await _hold(context, () async => named = await cards.get(entry.request.title));
    if (!isKnown || !context.mounted) {
      return;
    }
  }
  unawaited(Navigator.of(context).push(screenRoute<void>(RequestScreen(card: named, entry: entry))));
}

/// The question about a request that waits, for whoever decides, where everything about [item] is on the page already.
Future<void> decideOn(BuildContext context, BaseItemDto item, RequestEntry entry) async {
  final isApproved = await askQuestion(
    context,
    title: [nameOutside(item), if (entry.request.is4k) t('in_4k')].join(' · '),
    detail: describeWish(entry.request, today: ServicesScope.of(context).now()),
    answers: [(t('approve'), true), (t('decline'), false)],
    isOutside: true,
  );
  if (isApproved != null && context.mounted) {
    await decide(context, entry, isApproved: isApproved);
  }
}

/// What this person can still take back, in any quality.
TitleRequest? _findOwn(BuildContext context, OutsideTitle title) {
  final requests = SessionScope.of(context).requests;
  return requests.ownWaiting(title.normal) ?? requests.ownWaiting(title.in4k);
}

/// What could not be passed on and did not come in another way since, for whoever can try again.
TitleRequest? _findFailed(Report report, {required SeerrPerson me}) {
  bool isMissing(TitleRequest request) =>
      report.standing == Standing.failed || request.seasons.any((number) => report.seasons[number] == Standing.failed);
  return me.canDecide
      ? report.requests.where((request) => request.status == RequestStatus.failed && isMissing(request)).firstOrNull
      : null;
}

Future<void> _retry(BuildContext context, TitleRequest request) {
  final requests = SessionScope.of(context).requests;
  return _hold(context, () => requests.retry(request), done: t('request_done_now'));
}

bool _canRequest(BuildContext context, OutsideFacts facts, {required bool is4k}) {
  final (:title, me: _, :allowance) = facts;
  final isOpen = title.item.type == BaseItemKind.series
      ? title.openSeasons(is4k: is4k).isNotEmpty
      : _openStandings.contains(title.report(is4k: is4k).standing);
  return isOpen && allowance.allows(1) && _findObstacle(context, title, is4k: is4k) == null;
}

/// Why this person can ask for none of it. Null when they can.
String? _findObstacle(BuildContext context, OutsideTitle title, {bool is4k = false}) => switch (title.normal) {
  _ when !SessionScope.of(context).requests.canAsk(title.item, is4k: is4k) => t('error_not_allowed'),
  Report(standing: Standing.blocked) => t('request_blocked'),
  Report(isThere: true, serverId: _?) when title.inLibrary == null && title.openSeasons(is4k: is4k).isEmpty =>
    describeAbsence(title),
  _ => null,
};

/// Asks what has to be asked, and then for the title. For a series that is about the seasons in [ticked] first. With
/// [is4k] it is only wanted that way, which is all that some people may ask for.
Future<void> requestTitle(
  BuildContext context,
  OutsideFacts facts, {
  List<int> ticked = const [],
  bool is4k = false,
}) async {
  final (:title, :me, allowance: _) = facts;
  final requests = SessionScope.of(context).requests;
  final isOnly4k = is4k || !requests.canAsk(title.item) && requests.canAsk(title.item, is4k: true);
  if (_findObstacle(context, title, is4k: isOnly4k) case final String obstacle) {
    return ServicesScope.of(context).toasts.show(Toast(obstacle));
  }

  SeriesMatch? match;
  if (!title.isMatched) {
    match = await _askMatch(context, title);
    if (match == null || !context.mounted) {
      return;
    }
  }

  final kind = title.item.outside!.kind;
  final answer = kind == OutsideKind.series
      ? await _askSeasons(context, facts, ticked: ticked, is4k: isOnly4k)
      : await _askFilm(context, facts, is4k: isOnly4k);
  if (answer == null || !context.mounted) {
    return;
  }

  final isAtOnce = me.isApprovedAtOnce(kind, is4k: answer.is4k);
  await _hold(
    context,
    () => requests.ask(title, is4k: answer.is4k, seasons: answer.seasons, match: match),
    done: t(isAtOnce ? 'request_done_now' : 'request_done_waits'),
  );
}

/// Which series is meant, where the service could not tell by itself.
Future<SeriesMatch?> _askMatch(BuildContext context, OutsideTitle title) async {
  final requests = SessionScope.of(context).requests;
  var matches = const <SeriesMatch>[];
  final areKnown = await _hold(context, () async => matches = await requests.getMatches(title));
  if (!areKnown || !context.mounted) {
    return null;
  }

  final chosen = await showOptions(
    context,
    title: t('request_which_series'),
    options: [
      for (final match in matches)
        Option(
          value: match,
          label: match.name,
          detail: match.year == null ? match.overview : [match.year, ?match.overview].join(' · '),
        ),
    ],
    isOutside: true,
  );
  return chosen?.value;
}

/// Only asks when there is something to choose, or when a slip could not be taken back.
Future<SeasonAnswer?> _askFilm(BuildContext context, OutsideFacts facts, {required bool is4k}) async {
  final (:title, :me, allowance: _) = facts;
  final isAgain = title.report(is4k: is4k).standing == Standing.declined;
  final canAsk4k =
      !isAgain &&
      _openStandings.contains(title.in4k.standing) &&
      SessionScope.of(context).requests.canAsk(title.item, is4k: true);
  final choices = [if (!is4k) false, if (is4k || canAsk4k) true];
  if (!isAgain && choices.length == 1 && !me.isApprovedAtOnce(OutsideKind.film, is4k: is4k)) {
    return (seasons: const <int>[], is4k: is4k);
  }

  final name = {'name': title.item.name ?? ''};
  return _confirm(
    context,
    question: isAgain ? t('request_again_question', name) : t('request_question', name),
    kind: OutsideKind.film,
    me: me,
    choices: choices,
  );
}

Future<SeasonAnswer?> _askSeasons(
  BuildContext context,
  OutsideFacts facts, {
  required List<int> ticked,
  required bool is4k,
}) {
  final (:title, :me, :allowance) = facts;
  final Session(:requests, :seerr) = SessionScope.of(context);
  final open = title.openSeasons(is4k: is4k);
  String question(List<int> seasons) =>
      t('request_question_seasons', {'seasons': describeSeasons(seasons), 'name': title.item.name ?? ''});

  if (open.isNotEmpty && !seerr.facts!.takesSingleSeasons) {
    final regular = [...open.where((number) => number > 0)];
    final seasons = regular.isEmpty ? open : regular;
    return _confirmWhole(context, question: question(seasons), seasons: seasons, allowance: allowance, is4k: is4k);
  }

  final canAsk4k = !is4k && requests.canAsk(title.item, is4k: true);
  final isOnlyChoice =
      open.length == 1 &&
      open.toSet().containsAll(ticked) &&
      allowance.allows(1) &&
      (!canAsk4k || listEquals(open, title.openSeasons(is4k: true)));
  return isOnlyChoice
      ? _confirm(
          context,
          question: question(open),
          kind: OutsideKind.series,
          me: me,
          choices: [is4k, if (canAsk4k) true],
          seasons: open,
        )
      : chooseSeasons(
          context,
          title: title,
          me: me,
          allowance: allowance,
          ticked: ticked,
          is4k: is4k,
          canAsk4k: canAsk4k,
        );
}

/// The [choices] are whether it is in 4K.
Future<SeasonAnswer?> _confirm(
  BuildContext context, {
  required String question,
  required OutsideKind kind,
  required SeerrPerson me,
  required List<bool> choices,
  List<int> seasons = const [],
}) async {
  final areAtOnce = {for (final is4k in choices) me.isApprovedAtOnce(kind, is4k: is4k)};
  final is4k = await askQuestion<bool?>(
    context,
    title: question,
    // Where that depends on the quality, only the message afterwards can tell.
    detail: areAtOnce.length == 1 ? t(areAtOnce.single ? 'request_right_away' : 'request_needs_approval') : null,
    answers: [for (final is4k in choices) (t(is4k ? 'request_in_4k' : 'request'), is4k), (t('cancel'), null)],
    isOutside: true,
  );
  return is4k == null ? null : (seasons: seasons, is4k: is4k);
}

/// For a server that takes only all [seasons] at once.
Future<SeasonAnswer?> _confirmWhole(
  BuildContext context, {
  required String question,
  required List<int> seasons,
  required Allowance allowance,
  required bool is4k,
}) async {
  final isAllowed = allowance.allows(seasons.length);
  final isSure = await askQuestion(
    context,
    title: question,
    detail: isAllowed
        ? t('request_whole_series')
        : t('request_whole_too_many', {
            'seasons': plural('season_count', seasons.length),
            'left': formatNumber(allowance.left!),
          }),
    answers: [if (isAllowed) (t(is4k ? 'request_in_4k' : 'request'), true), (t('cancel'), false)],
    isOutside: true,
  );
  return isSure ?? false ? (seasons: seasons, is4k: is4k) : null;
}

Future<void> takeBack(BuildContext context, BaseItemDto item, TitleRequest request) async {
  final isSure = await askQuestion(
    context,
    title: t('request_take_back_question', {'name': item.name ?? ''}),
    detail: request.seasons.isEmpty ? null : describeSeasons(request.seasons),
    answers: [(t('keep'), false), (t('take_back'), true)],
    isOutside: true,
  );
  if ((isSure ?? false) && context.mounted) {
    final requests = SessionScope.of(context).requests;
    await _hold(context, () => requests.withdraw(request), done: t('taken_back'));
  }
}

/// The menu for holding OK on something outside. What turns out to be in the library has its ordinary one.
Future<void> showOutsideMenu(BuildContext context, BaseItemDto item) async {
  if (!_isThere(context, item)) {
    return _showMenu(context, item);
  }

  // More of what is there can wait for a yes or no.
  if (SessionScope.of(context).seerr.person?.canDecide ?? false) {
    OutsideFacts? facts;
    final isKnown = await _hold(context, () async => facts = await loadOutside(context, item));
    if (isKnown && context.mounted) {
      final ours = facts!.title.inLibrary;
      await (ours == null
          ? _showMenu(context, item)
          : showItemMenu(context, ours, special: _decisions(context, facts!)));
    }
    return;
  }

  await _find(context, item, (ours) => ours == null ? _showMenu(context, item) : showItemMenu(context, ours));
}

Future<void> _showMenu(BuildContext context, BaseItemDto item) {
  final details = ItemAction(label: t('open_details'), icon: AppIcons.info, onSelect: () => openItem(context, item));
  return showActionMenu(
    context,
    title: nameOutside(item),
    actions: [details],
    isOutside: true,
    complete: item.type == BaseItemKind.person
        ? null
        : () async {
            final facts = await loadOutside(context, item);
            return switch (facts.title.inLibrary) {
              _ when !context.mounted => [details],
              final BaseItemDto ours => itemActions(context, ours, special: _decisions(context, facts)),
              null => [details, ...outsideActions(context, facts)],
            };
          },
  );
}

/// For the play key on something outside. Only plays what is in the library after all. Returns whether it was used.
bool playOutside(BuildContext context, BaseItemDto item) {
  if (!_isThere(context, item)) {
    return false;
  }

  unawaited(_find(context, item, (ours) => ours == null ? _tellWhyNot(context, item) : playWithKey(context, ours)));
  return true;
}

bool _isThere(BuildContext context, BaseItemDto item) =>
    SessionScope.of(context).requests.reportOf(item).standing == Standing.there;

/// Of something that is there, but that this person has nothing of to play.
void _tellWhyNot(BuildContext context, BaseItemDto item) {
  final isKept = SessionScope.of(context).requests.isKept(item) ?? false;
  ServicesScope.of(context).toasts.show(Toast(t(isKept ? 'request_not_shared' : 'nothing_to_play')));
}

/// Looks for our own item. [onAnswer] gets null when this person cannot see it.
Future<void> _find(BuildContext context, BaseItemDto item, void Function(BaseItemDto? ours) onAnswer) async {
  final requests = SessionScope.of(context).requests;
  BaseItemDto? ours;
  if (await _hold(context, () async => ours = await requests.findInLibrary(item)) && context.mounted) {
    onAnswer(ours);
  }
}
