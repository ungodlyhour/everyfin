import 'dart:async';

import 'package:core/core.dart';
import 'package:core/request_offers.dart';
import 'package:core/request_words.dart';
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

/// The screen is held, so that nothing is asked for twice. Back ends the wait and not the act, whose message still
/// comes. Returns whether it worked.
Future<bool> _hold(BuildContext context, Future<void> Function() act, {String? done}) =>
    holdWhile(context, attempt(context, act, done: done), onBack: () => false);

/// Opens the trailer of a title outside, for someone who may play anything.
VoidCallback? outsideTrailer(BuildContext context, BaseItemDto item) =>
    SessionScope.of(context).profile.canPlayMedia ? trailerElsewhere(context, item) : null;

/// What someone can do about a title outside, on its page and in the menu of its card.
List<ItemAction> outsideActions(BuildContext context, OutsideFacts facts) {
  final trailer = outsideTrailer(context, facts.title.item);
  return [
    ..._actionsFor(context, facts, _offersOf(context, facts).ofTitle),
    if (trailer != null) ItemAction(label: t('trailer'), icon: AppIcons.trailer, onSelect: trailer),
  ];
}

/// What is left to do about a film or series of ours, in the menu of its page.
List<ItemAction> ownPageActions(BuildContext context, OutsideFacts facts) =>
    _actionsFor(context, facts, _offersOf(context, facts).ofOwnPage);

/// For the end of the seasons we have.
ItemAction? moreSeasons(BuildContext context, OutsideFacts facts) => switch (_offersOf(context, facts).moreSeasons) {
  (final offer, final standing) => ItemAction(
    label: offer.label,
    icon: standing == null ? AppIcons.add : signOf(standing)?.icon ?? AppIcons.error,
    onSelect: () => _take(context, facts, offer),
  ),
  null => null,
};

RequestOffers _offersOf(BuildContext context, OutsideFacts facts) =>
    RequestOffers(SessionScope.of(context).requests, facts);

List<ItemAction> _decisions(BuildContext context, OutsideFacts facts) =>
    _actionsFor(context, facts, _offersOf(context, facts).decisions);

List<ItemAction> _actionsFor(BuildContext context, OutsideFacts facts, List<RequestOffer> offers) => [
  for (final offer in offers)
    ItemAction(
      label: offer.label,
      icon: switch (offer.kind) {
        OfferKind.takeBack || OfferKind.decline => AppIcons.close,
        OfferKind.approve || OfferKind.decide => AppIcons.check,
        OfferKind.request || OfferKind.request4k => AppIcons.add,
        OfferKind.retry => AppIcons.refresh,
      },
      isMain: offer.isMain,
      onSelect: () => _take(context, facts, offer),
    ),
];

Future<void> _take(BuildContext context, OutsideFacts facts, RequestOffer offer) {
  final RequestOffer(:kind, :request, :ticked) = offer;
  final item = facts.title.item;
  RequestEntry entry() => (request: request!, report: facts.title.report(is4k: request.is4k));
  return switch (kind) {
    OfferKind.takeBack => takeBack(context, item, request!),
    OfferKind.approve => decide(context, entry(), isApproved: true),
    OfferKind.decline => decide(context, entry(), isApproved: false),
    OfferKind.decide => decideOn(context, item, entry()),
    OfferKind.request => requestTitle(context, facts, ticked: ticked),
    OfferKind.request4k => requestTitle(context, facts, is4k: true),
    OfferKind.retry => _retry(context, request!),
  };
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
  final isApproved = await _ask(context, askToDecide(item, entry.request, today: ServicesScope.of(context).now()));
  if (isApproved != null && context.mounted) {
    await decide(context, entry, isApproved: isApproved);
  }
}

Future<T?> _ask<T>(BuildContext context, Question<T> question) =>
    askQuestion(context, title: question.title, detail: question.detail, answers: question.answers, isOutside: true);

Future<void> _retry(BuildContext context, TitleRequest request) {
  final requests = SessionScope.of(context).requests;
  return _hold(context, () => requests.retry(request), done: t('request_done_now'));
}

/// Asks what has to be asked, and then for the title. For a series that is about the seasons in [ticked] first. With
/// [is4k] it is only wanted that way, which is all that some people may ask for.
Future<void> requestTitle(
  BuildContext context,
  OutsideFacts facts, {
  List<int> ticked = const [],
  bool is4k = false,
}) async {
  final title = facts.title;
  final requests = SessionScope.of(context).requests;
  final offers = RequestOffers(requests, facts);
  final isOnly4k = offers.isOnlyIn4k(is4k: is4k);
  if (offers.findObstacle(is4k: isOnly4k) case final String obstacle) {
    return ServicesScope.of(context).toasts.show(Toast(obstacle));
  }

  SeriesMatch? match;
  if (!title.isMatched) {
    match = await _askMatch(context, title);
    if (match == null || !context.mounted) {
      return;
    }
  }

  final answer = await switch (offers.questionFor(ticked: ticked, is4k: isOnly4k)) {
    NothingToAsk(:final answer) => Future.value(answer),
    AskToConfirm(:final question) => _ask(context, question),
    AskForSeasons(:final ticks) => chooseSeasons(context, ticks),
  };
  if (answer == null || !context.mounted) {
    return;
  }

  await _hold(
    context,
    () => requests.ask(title, is4k: answer.is4k, seasons: answer.seasons, match: match),
    done: offers.describeDone(answer),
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

Future<void> takeBack(BuildContext context, BaseItemDto item, TitleRequest request) async {
  final isSure = await _ask(context, askToTakeBack(item, request));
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
    final isKnown = await _hold(context, () async => facts = await SessionScope.of(context).requests.getFacts(item));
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
            final facts = await SessionScope.of(context).requests.getFacts(item);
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
