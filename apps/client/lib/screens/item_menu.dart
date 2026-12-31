import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../components/button_row.dart';
import '../components/lower_edge.dart';
import '../components/option_menu.dart';
import '../components/room.dart';
import '../components/toasts.dart';
import '../constants.dart';
import '../download_words.dart';
import '../i18n.dart';
import '../icons.dart';
import '../input/back.dart';
import '../scope.dart';
import 'action_sheet.dart';
import 'attempt.dart';
import 'books/book_screen.dart';
import 'details/media_info_page.dart';
import 'downloads/offer_sheet.dart';
import 'downloads/take_along.dart';
import 'item_dialogs.dart';
import 'live_tv/live_tv_actions.dart';
import 'open_item.dart';
import 'photos/photo_info.dart';
import 'play_item.dart';
import 'remote/device_panel.dart';
import 'requests/request_actions.dart';
import 'simple_home/care/care.dart';
import 'subtitle_files.dart';
import 'title_sheet.dart';
import 'web_pages.dart';

class ItemAction {
  const ItemAction({
    required this.label,
    required this.icon,
    required this.onSelect,
    this.detail,
    this.word,
    this.isOn = false,
    this.isMain = false,
  });

  final String label;
  final String? detail;
  final IconData icon;
  final FutureOr<void> Function() onSelect;

  /// Says it as short as a button does, for what people do with a title all the time. See [ActionSheet].
  final String? word;

  /// Whether that is in force.
  final bool isOn;

  /// Whether it is the one thing that most people want.
  final bool isMain;

  RowAction toButton() => RowAction(
    label: label,
    word: word,
    icon: icon,
    isOn: isOn,
    isMain: isMain,
    onSelect: () => unawaited(Future.sync(onSelect)),
  );
}

/// What can be done with an item wherever it is shown, for when select is held down on it.
///
/// [special] is what only the list it is in can do, such as moving it within a playlist. [pageId] is what
/// the page around it is about: nothing leads there again, and its own menu leaves out what has a button there. [onPlay]
/// is how it plays from a list that has a way of its own for that, also on another device.
List<ItemAction> itemActions(
  BuildContext context,
  BaseItemDto item, {
  List<ItemAction> special = const [],
  String? pageId,
  Future<void> Function()? onPlay,
}) => [
  if (item.id != pageId) ..._playActions(context, item, onPlay: onPlay),
  ...special,
  if (item.id != pageId) ...[
    // Songs have no page.
    if (!item.isSong)
      ItemAction(
        label: t('open_details'),
        icon: AppIcons.info,
        onSelect: () => item.type == BaseItemKind.photo ? showPhotoInfo(context, item) : openItem(context, item),
      ),
    if (item.canMarkPlayed) playedAction(context, item),
    if (item.canFavorite) favoriteAction(context, item),
    ?downloadAction(context, item),
  ],
  ?downloadAsAction(context, item),
  ...nextEpisodesActions(context, item),
  if (canPlayItem(context, item))
    ItemAction(
      label: t('play_on'),
      icon: AppIcons.cast,
      onSelect: () => playOnDevice(context, item, onPlay: onPlay),
    ),
  ?putOnHomePage(context, item),
  ..._listActions(context, item),
  ..._linkActions(context, item, pageId: pageId),
  ?sitesAction(context, item),
  ..._fileActions(context, item, isOwnPage: item.id == pageId),
  // On a narrow page nothing else leads there at once.
  if (Room.of(context).isNarrow && !(ModalRoute.of(context)?.isFirst ?? true))
    ItemAction(label: t('home'), icon: AppIcons.home, onSelect: () => goHome(context)),
];

ItemAction? putOnHomePage(BuildContext context, BaseItemDto item) => careOf(SessionScope.of(context)).canPut(item)
    ? ItemAction(
        label: t('care_more'),
        icon: AppIcons.home,
        onSelect: () => openCare(context, title: item),
      )
    : null;

List<ItemAction> _playActions(BuildContext context, BaseItemDto item, {Future<void> Function()? onPlay}) {
  if (canReadItem(context, item)) {
    return [
      ItemAction(
        label: t(item.isStarted ? 'read_on' : 'read'),
        icon: AppIcons.book,
        isMain: true,
        onSelect: () => openBook(context, item),
      ),
      if (item.isStarted)
        ItemAction(
          label: t('read_from_start'),
          word: t('watch_from_start'),
          icon: AppIcons.replay,
          onSelect: () => openBook(context, item, isFromStart: true),
        ),
    ];
  }

  if (!canPlayItem(context, item)) {
    return const [];
  }

  return [
    ...startActions(context, item, onPlay: onPlay),
    if (item.isHolder)
      ItemAction(
        label: t('shuffle'),
        word: t('shuffle'),
        icon: AppIcons.shuffle,
        onSelect: () => shuffleItem(context, item),
      ),
    ...queueActions(context, item),
    if (item.isMusic)
      ItemAction(
        label: t('instant_mix'),
        icon: AppIcons.mix,
        onSelect: () => SessionScope.of(context).music.playMix(item),
      ),
  ];
}

/// The ways to start something that can be played: first from where it was left, and then from its start. See [itemActions]
/// for [onPlay], which is the only one then.
List<ItemAction> startActions(BuildContext context, BaseItemDto item, {Future<void> Function()? onPlay}) {
  final isResumable = onPlay == null && !item.isHolder && item.resumePosition > Duration.zero;
  return [
    ItemAction(
      label: isResumable ? t('resume_now') : t('play'),
      icon: AppIcons.play,
      isMain: true,
      onSelect: onPlay ?? () => playItem(context, item),
    ),
    if (isResumable)
      ItemAction(
        label: t('play_from_start'),
        word: t('watch_from_start'),
        icon: AppIcons.replay,
        onSelect: () => SessionScope.of(context).player.play(item),
      ),
  ];
}

/// What can be done with music while other music plays.
List<ItemAction> queueActions(BuildContext context, BaseItemDto item) {
  final music = SessionScope.of(context).music;
  if (music.song.value == null || !(item.isMusic || item.isHeard)) {
    return const [];
  }

  return [
    ItemAction(label: t('play_after_this'), icon: AppIcons.next, onSelect: () => music.addToQueue(item, isNext: true)),
    ItemAction(label: t('queue_add'), icon: AppIcons.queue, onSelect: () => music.addToQueue(item)),
  ];
}

ItemAction playedAction(BuildContext context, BaseItemDto item) {
  final library = SessionScope.of(context).library;
  return ItemAction(
    label: item.isBook
        ? t(item.isPlayed ? 'mark_unfinished' : 'mark_finished')
        : t(item.isPlayed ? 'mark_unwatched' : 'mark_watched'),
    word: t(item.isBook ? 'finished' : 'watched'),
    icon: item.isPlayed ? AppIcons.watched : AppIcons.check,
    isOn: item.isPlayed,
    onSelect: () => attempt(context, () => library.setPlayed(item.id!, isPlayed: !item.isPlayed)),
  );
}

/// [onSelect] is for what shows [item] without loading it again.
ItemAction favoriteAction(BuildContext context, BaseItemDto item, {FutureOr<void> Function()? onSelect}) {
  final library = SessionScope.of(context).library;
  return ItemAction(
    label: t(item.isFavorite ? 'favorite_remove' : 'favorite_add'),
    word: t('favorite'),
    icon: item.isFavorite ? AppIcons.favorite : AppIcons.favoriteBorder,
    isOn: item.isFavorite,
    onSelect: onSelect ?? () => attempt(context, () => library.setFavorite(item.id!, isFavorite: !item.isFavorite)),
  );
}

/// Takes a title along on this device, or away from it again. Null where nothing can.
ItemAction? downloadAction(BuildContext context, BaseItemDto item) {
  final session = SessionScope.of(context);
  final progress = session.here?.progressOf(item);
  if (progress == null) {
    return mayTakeAlong(session, item)
        ? ItemAction(
            label: t('download'),
            word: t('download'),
            icon: AppIcons.download,
            onSelect: () => takeAlong(context, [item]),
          )
        : null;
  }

  final isHere = progress.phase == FetchPhase.done;
  final isMadeLater = session.here!.nightOfItem(item) != null;
  return ItemAction(
    label: t('download_remove'),
    word: isHere ? t('on_this_device') : t(isMadeLater ? 'download_overnight' : 'download_coming'),
    icon: isHere ? AppIcons.downloaded : AppIcons.downloading,
    isOn: true,
    onSelect: () => removeFromHere(context, item),
  );
}

/// The same in a quality that is chosen for this once, also for what is here in another one. Null where there is only one.
ItemAction? downloadAsAction(BuildContext context, BaseItemDto item) {
  final session = SessionScope.of(context);
  return mayTakeAlong(session, item) && session.profile.canShrink(item)
      ? ItemAction(
          label: t('download_as'),
          detail: describeTaken(session.here!, item),
          icon: AppIcons.quality,
          onSelect: () => takeAlong(context, [item], isAsked: true),
        )
      : null;
}

/// What somebody can change about the next episodes of the series that [item] is, or belongs to, once any of that is here or on
/// its way: how many are to be ready, and whether those that were watched make room.
List<ItemAction> nextEpisodesActions(BuildContext context, BaseItemDto item) {
  final session = SessionScope.of(context);
  final series = item.type == BaseItemKind.series ? item : item.seriesCard;
  if (series.id == null || !mayTakeAlong(session, series)) {
    return const [];
  }

  final here = session.here!;
  final wish = here.findNextOf(series);
  if (wish == null && here.findLastOf(series) == null) {
    return const [];
  }

  final removesWatched = wish?.removesWatched ?? ServicesScope.of(context).preferences.removesWatched.value;
  return [
    ItemAction(
      label: t('download_keep_next'),
      detail: describeReadyCount(wish?.readyCount ?? 0),
      icon: AppIcons.series,
      onSelect: () => _changeReadyCount(context, series),
    ),
    if (wish != null && wish.isMovingOn)
      ItemAction(
        label: t('download_remove_seen'),
        detail: t(removesWatched ? 'on' : 'off'),
        icon: AppIcons.watched,
        onSelect: () => here.setRemoval(wish, isOn: !removesWatched),
      ),
  ];
}

Future<void> _changeReadyCount(BuildContext context, BaseItemDto series) async {
  final Session(:here, :preferences) = SessionScope.of(context);
  final wish = here!.findNextOf(series);
  final before = wish?.readyCount ?? 0;
  final count = await chooseReadyCount(context, selected: before, canBeNone: true);
  if (count == null || count == before || !context.mounted) {
    return;
  }

  if (wish == null) {
    await keepNextReady(context, series, count: count, quality: here.findLastOf(series)?.quality);
    return;
  }

  if (count > 0) {
    preferences.readyCount.value = count;
  }
  await here.keepReady(wish, count);
}

List<ItemAction> _listActions(BuildContext context, BaseItemDto item) {
  final session = SessionScope.of(context);
  return [
    if (PinnedRow.canBe(item)) _pinAction(context, item),
    if (session.watching.canRemove(item)) ...[
      _removeAction(context, item),
      if (item.type == BaseItemKind.episode && item.seriesId != null) _removeAction(context, item.seriesCard),
    ] else if (item.canPlay && !item.isHolder && item.isInProgress)
      _removeAction(context, item, mayForget: true),
    if (item.canJoinPlaylist)
      ItemAction(label: t('add_to_playlist'), icon: AppIcons.playlistAdd, onSelect: () => addToPlaylist(context, item)),
    if (item.canJoinCollection && session.profile.canManageCollections)
      ItemAction(
        label: t('add_to_collection'),
        icon: AppIcons.collection,
        onSelect: () => addToCollection(context, item),
      ),
  ];
}

ItemAction _removeAction(BuildContext context, BaseItemDto item, {bool mayForget = false}) => ItemAction(
  label: t(item.type == BaseItemKind.series ? 'remove_series_from_continue' : 'remove_from_continue'),
  detail: item.type == BaseItemKind.series
      ? t('remove_series_from_continue_detail')
      : mayForget
      ? t('remove_from_continue_detail')
      : null,
  icon: AppIcons.close,
  onSelect: () async {
    final session = SessionScope.of(context);
    final toasts = ServicesScope.of(context).toasts;
    Undo? undo;
    var kept = false;
    final done = await attempt(context, () async {
      kept =
          (item.isVideo || item.type == BaseItemKind.series) && await session.plugin.confirms(PluginFeature.watching);
      if (session.isOver) {
        return;
      }
      if (kept) {
        undo = await session.watching.remove(item.id!);
      } else if (mayForget) {
        await session.editor.forgetPosition(item.id!);
      } else {
        throw const ChangedMeanwhile();
      }
    });
    if (!done || !kept || session.isOver) {
      return;
    }

    final text = t('removed_from_continue');
    void putBack(BuildContext page) => unawaited(attempt(page, undo!, done: t('undone')));
    if (undo == null || !context.mounted || !DoneLine.offer(context, text, putBack)) {
      toasts.show(Toast(text, subject: 'attempt'));
    }
  },
);

ItemAction _pinAction(BuildContext context, BaseItemDto item) {
  final rows = SessionScope.of(context).home.rows;
  final toasts = ServicesScope.of(context).toasts;
  return rows.has(item)
      ? ItemAction(label: t('home_unpin'), icon: AppIcons.home, onSelect: () => rows.remove(item.id!))
      : ItemAction(
          label: t('home_pin'),
          icon: AppIcons.home,
          onSelect: () {
            rows.pin(item);
            toasts.show(Toast(t('home_pinned'), icon: AppIcons.home, subject: 'home'));
          },
        );
}

/// The way to whatever the item is part of.
List<ItemAction> _linkActions(BuildContext context, BaseItemDto item, {required String? pageId}) {
  ItemAction? link(String label, IconData icon, BaseItemDto to) =>
      to.id == null || to.id == pageId || to.type == item.type
      ? null
      : ItemAction(label: label, icon: icon, onSelect: () => openItem(context, to));

  final artists = item.artistItems.isEmpty ? item.albumArtists : item.artistItems;
  return [
    ?link(t('go_to_series'), AppIcons.series, item.seriesCard),
    ?link(
      t('go_to_season'),
      AppIcons.folder,
      BaseItemDto.of(
        id: item.seasonId,
        type: BaseItemKind.season,
        name: item.seasonName,
        seriesId: item.seriesId,
        seriesName: item.seriesName,
      ),
    ),
    ?link(
      t('go_to_album'),
      AppIcons.album,
      BaseItemDto.of(id: item.albumId, type: BaseItemKind.musicAlbum, name: item.album),
    ),
    for (final artist in artists.take(artistLinkLimit))
      ?link(
        t('go_to_artist', {'name': artist.name ?? ''}),
        AppIcons.person,
        BaseItemDto.of(id: artist.id, type: BaseItemKind.musicArtist, name: artist.name),
      ),
  ];
}

/// About the files on the server. The most dangerous comes last.
List<ItemAction> _fileActions(BuildContext context, BaseItemDto item, {required bool isOwnPage}) {
  final Profile(isAdministrator: isAdmin, :canManageSubtitles) = SessionScope.of(context).profile;
  final version = findOwnVersion(item);
  return [
    if (item.mediaSources.isNotEmpty)
      ItemAction(label: t('media_info'), icon: AppIcons.info, onSelect: () => openMediaInfo(context, item)),
    if (version != null && canManageSubtitles && item.canFindSubtitles)
      ItemAction(
        label: t('search_subtitles'),
        icon: AppIcons.subtitles,
        onSelect: () => findSubtitles(context, item, version),
      ),
    if (version != null && isAdmin && version.subtitleFiles.isNotEmpty)
      ItemAction(
        label: t('delete_subtitles'),
        icon: AppIcons.subtitles,
        onSelect: () => deleteSubtitles(context, version),
      ),
    if (isAdmin && item.canRefresh)
      ItemAction(label: t('refresh'), icon: AppIcons.refresh, onSelect: () => refreshItem(context, item)),
    ?editAction(context, item),
    if (isAdmin && item.mediaSources.any((source) => source.type == MediaSourceType.grouping))
      ItemAction(label: t('split_versions'), icon: AppIcons.versions, onSelect: () => splitVersions(context, item)),
    if (item.canDelete ?? false)
      ItemAction(
        label: t('delete'),
        icon: AppIcons.delete,
        onSelect: () => isOwnPage ? _deleteAndLeave(context, item) : deleteItem(context, item),
      ),
  ];
}

Future<void> _deleteAndLeave(BuildContext context, BaseItemDto item) async {
  final navigator = Navigator.of(context);
  final page = ModalRoute.of(context);
  // Deleting takes a while, so someone may have left the page or gone on from it.
  if (await deleteItem(context, item) && page != null && page.isActive) {
    page.isCurrent ? navigator.pop() : navigator.removeRoute(page);
  }
}

/// Something to do on a page: a button there, or an entry of its menu where there is no room for that.
class PageAction {
  PageAction(this.button, {ItemAction? entry, this.isLater = false})
    : entry = entry ?? ItemAction(label: button.label, icon: button.icon!, onSelect: button.onSelect);

  final RowAction button;
  final ItemAction entry;

  /// Whether the others are wanted more where there is room for few.
  final bool isLater;
}

/// The buttons of the page about [item], with its menu as the last of them. On a narrow page the main one and a few others
/// are there, and the rest begins the menu, before what is [special].
List<RowAction> pageActions(
  BuildContext context,
  BaseItemDto item,
  List<PageAction> actions, {
  List<ItemAction> special = const [],
  bool isMoreIconOnly = false,
}) {
  final isNarrow = Room.of(context).isNarrow;
  final ranked = isNarrow
      ? [
          for (final isLater in [false, true]) ...actions.where((action) => action.isLater == isLater),
        ]
      : actions;
  final others = ranked.where((action) => !action.button.isMain);
  final hidden = isNarrow ? {...others.skip(buttonsBesideMore)} : const <PageAction>{};
  return [
    for (final action in ranked)
      if (!hidden.contains(action)) action.button,
    ?moreAction(
      context,
      item,
      special: [for (final action in hidden) action.entry, ...special],
      isIconOnly: isMoreIconOnly,
    ),
  ];
}

/// The tick on a page about [item], which loads again once the server has taken the change.
RowAction playedButton(BuildContext context, BaseItemDto item) => RowAction(
  label: t(item.isBook ? 'finished' : 'watched'),
  icon: item.isPlayed ? AppIcons.watched : AppIcons.check,
  isOn: item.isPlayed,
  onSelect: playedAction(context, item).onSelect,
);

/// The heart there, for which the same goes.
RowAction favoriteButton(BuildContext context, BaseItemDto item, {bool isIconOnly = false}) => RowAction(
  label: t('favorite'),
  icon: item.isFavorite ? AppIcons.favorite : AppIcons.favoriteBorder,
  isOn: item.isFavorite,
  isIconOnly: isIconOnly,
  onSelect: favoriteAction(context, item).onSelect,
);

/// [downloadAction] on a page about [item].
PageAction? downloadPageAction(BuildContext context, BaseItemDto item) => switch (downloadAction(context, item)) {
  null => null,
  final entry => PageAction(entry.toButton(), entry: entry),
};

/// The button that opens the menu of a page about [item]. Null when there would be nothing in it.
RowAction? moreAction(
  BuildContext context,
  BaseItemDto item, {
  List<ItemAction> special = const [],
  bool isIconOnly = false,
}) => itemActions(context, item, special: special, pageId: item.id).isEmpty
    ? null
    : RowAction(
        label: t('more'),
        icon: AppIcons.more,
        isIconOnly: isIconOnly,
        onSelect: () => unawaited(showItemMenu(context, item, special: special, pageId: item.id)),
      );

/// Opens at once with what the card knows. Some of it, such as whether the item may be deleted, takes a request.
Future<void> showItemMenu(
  BuildContext context,
  BaseItemDto item, {
  List<ItemAction> special = const [],
  String? pageId,
  Future<void> Function()? onPlay,
}) async {
  if (item.isOutside) {
    return showOutsideMenu(context, item);
  }

  if (showBroadcastMenu(context, item)) {
    return;
  }

  final library = SessionScope.of(context).library;
  List<ItemAction> list(BaseItemDto item) =>
      itemActions(context, item, special: special, pageId: pageId, onPlay: onPlay);
  final known = list(item);
  // What asked may be gone by the time that more is known, such as a card in a list that has changed.
  List<ItemAction> find(BaseItemDto item) => context.mounted ? list(item) : known;
  if (Room.of(context).isNarrow && item.id != pageId) {
    final choice = await showTitleSheet(context, item, find: find);
    return context.mounted ? _run(context, choice) : null;
  }

  await showActionMenu(
    context,
    title: item.name ?? '',
    actions: known,
    complete: item.id == pageId ? null : () async => find(await library.getItem(item.id!)),
  );
}

/// Opens at once with [actions]. When all of them take a request, what [complete] brings replaces them. See [showPanel]
/// for [isOutside].
Future<void> showActionMenu(
  BuildContext context, {
  required String title,
  required List<ItemAction> actions,
  Future<List<ItemAction>> Function()? complete,
  bool isOutside = false,
}) async {
  final logger = ServicesScope.of(context).logger;
  List<Option<ItemAction>> list(List<ItemAction> actions) => [
    for (final action in actions) Option(value: action, label: action.label, detail: action.detail, icon: action.icon),
  ];

  Future<List<Option<ItemAction>>> update(Future<List<ItemAction>> Function() complete) async {
    try {
      return list(await complete());
    } on Exception catch (error, stack) {
      logger.error('The rest of the menu did not load', error, stack);
      return list(actions);
    }
  }

  final choice = await showOptions(
    context,
    title: title,
    options: list(actions),
    update: complete == null ? null : update(complete),
    isOutside: isOutside,
  );
  if (context.mounted) {
    await _run(context, choice?.value);
  }
}

Future<void> _run(BuildContext context, ItemAction? action) async {
  final logger = ServicesScope.of(context).logger;
  try {
    await action?.onSelect();
  } on Exception catch (error, stack) {
    logger.error('${action!.label} failed', error, stack);
  }
}
