import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/dialog.dart';
import '../../components/option_menu.dart';
import '../../components/sheet.dart';
import '../../components/toasts.dart';
import '../../constants.dart';
import '../../download_words.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../scope.dart';
import 'offer_sheet.dart';

/// Whether the person in [session] may have [item] on this device. The server says it of titles alone, and of an album or
/// a season always no. Whoever may only watch for so long each day gets no videos, as nobody would count them.
bool mayTakeAlong(Session session, BaseItemDto item) =>
    session.here != null &&
    session.profile.canDownload &&
    item.canTakeAlong &&
    !(session.time.isLimited && item.takesTime) &&
    (item.isHolder || (item.canDownload ?? true));

/// Takes [items] along on this device, several where people chose them in a list. Whoever has something to choose or to
/// know first is asked in a sheet, and otherwise one tap is enough. With [isAsked] they want to choose a quality for once.
/// Returns whether they are on their way then.
Future<bool> takeAlong(BuildContext context, List<BaseItemDto> items, {bool isAsked = false}) => switch (items) {
  [final only] when only.type == BaseItemKind.series => _chooseEpisodes(context, only, isAsked: isAsked),
  _ => _take(context, items, isAsked: isAsked),
};

/// Keeps so many of the next episodes of a [series] ready of which something else is here, in the [quality] of that.
Future<bool> keepNextReady(BuildContext context, BaseItemDto series, {required int count, required Quality? quality}) =>
    _take(context, [series], isAsked: false, quality: quality, readyCount: count);

/// Takes the files as they are on the server in the place of these [copies], for whoever got something else than they had
/// chosen.
Future<bool> takeOriginal(BuildContext context, List<BaseItemDto> copies) => _take(
  context,
  [
    ...{for (final copy in copies) copy.id: copy}.values,
  ],
  isAsked: false,
  quality: Quality.best,
  replacing: copies,
);

/// Takes [item] away from this device again, with all that was chosen with it, once somebody has said so twice. Where only
/// some [titles] of it were, it is those.
Future<void> removeFromHere(BuildContext context, BaseItemDto item, {List<BaseItemDto>? titles}) async {
  final here = SessionScope.of(context).here!;
  final isMeant = await confirm(
    context,
    question: t('download_remove_title', {'name': nameDownload(item)}),
    detail: t('download_remove_detail'),
    yes: t('remove'),
  );
  if (!isMeant) {
    return;
  }

  // One title goes wherever it came with, such as the next episodes of its series.
  final own = [...here.wishes.where((wish) => wish.kind != DownloadKind.title && wish.item.id == item.id)];
  if (own.isEmpty) {
    return here.removeTitles({
      for (final title in titles ?? [item]) title.id!,
    });
  }

  for (final wish in own) {
    await here.remove(wish);
  }
}

/// Of a series, those that come next, or one season.
Future<bool> _chooseEpisodes(BuildContext context, BaseItemDto series, {required bool isAsked}) async {
  final Session(:library, :here, :preferences) = SessionScope.of(context);
  final logger = ServicesScope.of(context).logger;
  final next = here!.findNextOf(series);
  final first = [
    // Who has them already may still want them in another quality.
    if (!(next?.isMovingOn ?? false) || isAsked)
      Option<BaseItemDto?>(
        value: null,
        label: t('download_keep_next'),
        detail: [describeReadyCount(_findReadyCount(preferences, next)), t('download_next_come')].join(' · '),
      ),
  ];
  Future<List<Option<BaseItemDto?>>> findSeasons() async {
    try {
      final seasons = await library.getSeasons(series.id!);
      return [
        ...first,
        for (final season in seasons)
          Option(
            value: season,
            label: season.name ?? '',
            detail: switch (season.childCount) {
              final int count => plural('episode_count', count),
              null => null,
            },
          ),
      ];
    } on Exception catch (error) {
      logger.debug('No seasons to take along: $error');
      return first;
    }
  }

  final chosen = await showOptions(context, title: t('download'), options: first, update: findSeasons());
  if (chosen == null || !context.mounted) {
    return false;
  }

  return _take(context, [chosen.value ?? series], isAsked: isAsked);
}

/// How many of the next episodes come when nobody says otherwise: as many as they have ready of this series by [wish], or as
/// they last wanted of another.
int _findReadyCount(PersonPreferences preferences, DownloadWish? wish) =>
    wish != null && wish.isMovingOn ? wish.readyCount : preferences.readyCount.value;

Future<bool> _take(
  BuildContext context,
  List<BaseItemDto> items, {
  required bool isAsked,
  Quality? quality,
  int? readyCount,
  List<BaseItemDto> replacing = const [],
}) async {
  final session = SessionScope.of(context);
  final services = ServicesScope.of(context);
  final Session(:here, :profile, preferences: person) = session;
  final videos = quality ?? person.downloadQuality.value;
  final music = quality ?? person.musicDownloadQuality.value;
  // Whoever takes the same thing again begins with how it is here.
  final own = isAsked && items.length == 1 ? here!.qualityOf(items.single) : null;
  final next = items.length == 1 ? here!.findNextOf(items.single) : null;
  final draft = OfferDraft(
    here: here!,
    items: items,
    canShrink: profile.canShrink,
    logger: services.logger,
    videos: own ?? videos ?? Quality.best,
    music: own ?? music ?? Quality.best,
    readyCount: readyCount ?? _findReadyCount(person, next),
    removesWatched: next?.removesWatched,
    replacing: replacing,
  );
  final hasToChoose = isAsked || draft.parts.any((part) => (part == OfferPart.music ? music : videos) == null);
  // A server that takes longer than a moment has time to be seen thinking.
  await draft.ask().timeout(offerPatience, onTimeout: () {});
  final isQuick = !hasToChoose && draft.offer != null && draft.error == null;
  final time = person.downloadTime.value;
  // Whoever has never heard that they can wait for the night is asked once.
  final isTimeKnown = time != null || !draft.canWait;
  if (isQuick && isTimeKnown && !draft.isWorthAsking && !_isLineHeld(services)) {
    if (time == DownloadTime.overnight) {
      await draft.foretellNight().timeout(offerPatience, onTimeout: () {});
    }
    return _add(services, person, draft, time: time);
  }

  return context.mounted &&
      (await Navigator.of(context).push(
            OverRoute<bool>(
              (_) => OfferSheet(
                draft,
                isAsked: hasToChoose,
                onAdd: ({required mayCost, required time}) =>
                    _add(services, person, draft, mayCost: mayCost, time: time),
              ),
              from: context,
            ),
          ) ??
          false);
}

/// Whether nothing comes in here before somebody has allowed that.
bool _isLineHeld(Services services) => isLineCostly(services) && !services.preferences.downloadsMayCost.value;

Future<bool> _add(
  Services services,
  PersonPreferences person,
  OfferDraft draft, {
  bool? mayCost,
  required DownloadTime? time,
}) async {
  final items = draft.items;
  final name = items.length == 1 ? nameDownload(draft.offer!.holder ?? items.single) : plural('titles', items.length);
  final isLater = draft.canWait && time == DownloadTime.overnight;
  final ready = isLater && draft.nightCount == 1 ? describeReady(draft.night?.readyAt, now: services.now()) : null;
  try {
    await draft.add(mayCost: mayCost, time: draft.isNightRefused ? DownloadTime.now : time ?? DownloadTime.now);
    if (draft.readyCount > 0) {
      person.readyCount.value = draft.readyCount;
    }
    services.toasts.show(
      Toast(
        [
          name,
          if (ready != null) t('download_night_ready_by', {'time': ready}),
        ].join(' · '),
        title: t(isLater ? 'download_night_begins' : 'download_begins'),
        icon: isLater ? AppIcons.sleep : AppIcons.download,
        subject: 'download',
      ),
    );
    unawaited(services.platform.titles?.askToShow());
    return true;
  } on NoRoomLeft {
    services.toasts.show(Toast(t('download_no_room'), title: name, icon: AppIcons.error, subject: 'download'));
    return false;
  }
}
