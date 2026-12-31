import 'dart:async';
import 'dart:math';

import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../app.dart';
import '../../components/dialog.dart';
import '../../components/fitted_line.dart';
import '../../components/hand_button.dart';
import '../../components/item_card.dart';
import '../../components/link_section.dart';
import '../../components/message_panel.dart';
import '../../components/observe.dart';
import '../../components/room.dart';
import '../../components/room_text.dart';
import '../../components/row_list.dart';
import '../../components/section_column.dart';
import '../../components/shelf_row.dart';
import '../../components/single_stop.dart';
import '../../components/while_in_front.dart';
import '../../constants.dart';
import '../../download_words.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../icons.dart';
import '../../input/hands.dart';
import '../../platform/platform.dart';
import '../../scope.dart';
import '../../theme.dart';
import '../item_menu.dart';
import '../open_item.dart';
import '../play_item.dart';
import 'away_line.dart';
import '../settings/settings_page.dart';
import 'download_settings.dart';
import 'take_along.dart';

/// What this person has on this device, as a page of its own.
void openHere(BuildContext context) => unawaited(
  Navigator.of(context).push(
    screenRoute<void>(
      PlaceScreen(
        title: t('on_this_device'),
        builder: (node) => HereView(focusNode: node),
      ),
    ),
  ),
);

/// What is on this device for whoever is watching, what is on its way, and how much room that takes.
class HereView extends StatefulWidget {
  const HereView({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  State<HereView> createState() => _HereViewState();
}

class _HereViewState extends State<HereView> {
  static const _wide = Size(142, 80);
  static const _tightWide = Size(108, 61);
  static const _square = Size.square(80);
  static const _tightSquare = Size.square(61);
  static const _aboveTitle = 14.0;
  static const _textHeight = 18.0;

  late final Session _session = SessionScope.of(context);
  late final Services _services = ServicesScope.of(context);
  late final PersonDownloads _here = _session.here!;
  TitlePlace? _place;

  @override
  void initState() {
    super.initState();
    unawaited(_measure());
  }

  /// How much room there is where new files go, or on the device itself while a card is not there.
  Future<void> _measure() async {
    try {
      final places = await _services.platform.titles!.findPlaces();
      final chosen = _services.preferences.downloadPlace.value;
      if (mounted) {
        setState(() => _place = places.where((place) => place.id == chosen).firstOrNull ?? places.first);
      }
    } on Exception catch (error, stack) {
      _services.logger.error('Nobody knows how much room there is', error, stack);
    }
  }

  /// Whoever looks at it sees how far the server is, and gets at once what is made.
  Future<void> _look() async {
    if (_here.hasNights) {
      unawaited(_here.askNights());
    }
    await _measure();
  }

  Future<void> _removeWatched(List<BaseItemDto> watched) async {
    if (await confirm(
      context,
      question: plural('download_remove_watched_question', watched.length),
      detail: t('download_remove_detail'),
      yes: t('remove'),
    )) {
      await _here.removeTitles({for (final title in watched) title.id!});
      await _measure();
    }
  }

  @override
  Widget build(BuildContext context) => WhileInFront(
    every: downloadRoomInterval,
    onTurn: _look,
    child: ObserveAll([
      _services.downloads!.revision,
      _services.downloads!.progress,
      _session.isWithoutServer,
      _session.library.revision,
      _session.plugin.answer,
    ], builder: _buildAll),
  );

  Widget _buildAll(BuildContext context) {
    final groups = groupTitles(_here);
    final unfinished = [..._here.wishes.where((wish) => _here.sumUp(wish).phase != FetchPhase.done)];
    final coming = _listComing(unfinished);
    final watched = _here.watched;
    final (heard, seen) = (<HereGroup>[], <HereGroup>[]);
    for (final group in groups) {
      (group.isHeard ? heard : seen).add(group);
    }
    return Padding(
      padding: EdgeInsets.only(top: Room.of(context).headTop),
      child: SectionColumn(
        firstNode: widget.focusNode,
        isAutofocused: false,
        isLazy: true,
        sections: [
          if (_session.isWithoutServer.value) awayLine(context),
          _buildRoom(),
          if (_here.wishes.isEmpty) _buildEmpty(),
          if (coming.isNotEmpty) ...[
            _title(t('download_coming_title')),
            for (final wish in coming) ...[
              _buildComing(wish),
              ?_buildStuck(wish),
              ?_buildInstead('coming-${wish.key}', wish.titles),
            ],
          ],
          if (seen.isNotEmpty) ...[
            _title(t('download_films')),
            for (final group in seen) ...[_buildGroup(group), ?_buildInsteadOf(group, unfinished)],
            if (watched.isNotEmpty)
              linkSection(
                context,
                id: 'watched',
                text: t('download_remove_watched', {
                  'size': formatSize(watched.fold(0, (sum, title) => sum + _here.reportOf(title).received)),
                }),
                onSelect: () => unawaited(_removeWatched(watched)),
              ),
          ],
          if (heard.isNotEmpty) ...[_title(t('download_heard')), for (final group in heard) _buildGroup(group)],
          linkSection(
            context,
            id: 'settings',
            text: t('download_settings'),
            onSelect: () => openSubject(context, const DownloadSettings()),
          ),
        ],
      ),
    );
  }

  /// Those of them that have a line. The next episodes have none of their own while they come with their season anyway.
  List<DownloadWish> _listComing(List<DownloadWish> unfinished) {
    final others = {
      for (final wish in unfinished)
        if (wish.kind != DownloadKind.next) ...wish.titles.map((title) => title.id),
    };
    bool isOwn(BaseItemDto title) => !others.contains(title.id) && _here.reportOf(title).phase != FetchPhase.done;
    return [...unfinished.where((wish) => wish.kind != DownloadKind.next || wish.titles.any(isOwn))];
  }

  Section _title(String title) => Section(
    id: title,
    height: ShelfTitle.heightOf(context) + _aboveTitle,
    canFocus: false,
    builder: (_, {required isAutofocused}) => Padding(
      padding: const EdgeInsets.only(top: _aboveTitle),
      child: ShelfTitle(title, isActive: true),
    ),
  );

  Section _buildRoom() => Section(
    id: 'room',
    height: 64 * RoomText.growthOf(context),
    canFocus: false,
    builder: (_, {required isAutofocused}) => _RoomLine(place: _place, own: _here.size),
  );

  Section _buildEmpty() => Section(
    id: 'empty',
    height: 220 * RoomText.growthOf(context),
    canFocus: false,
    builder: (_, {required isAutofocused}) => MessagePanel(message: t('download_none'), icon: AppIcons.download),
  );

  Size _pictureOf(BaseItemDto item) {
    final isNarrow = Room.of(context).isNarrow;
    return PictureRow.fitPicture(
      context,
      item.isMusic || item.type == BaseItemKind.audioBook || item.isBook
          ? (isNarrow ? _tightSquare : _square)
          : (isNarrow ? _tightWide : _wide),
    );
  }

  Widget _drawPicture(BaseItemDto item, Size size) =>
      ItemPicture(item: item, artwork: size.aspectRatio > 1 ? item.wide : item.poster, width: size.width);

  /// Counts what can be watched here. Whether the whole series is watched remains up to the server.
  BaseItemDto _cardOf(HereGroup group) {
    final item = group.item;
    if (item.type != BaseItemKind.series) {
      return item;
    }

    final left = group.titles.where((episode) => !episode.isPlayed).length;
    return BaseItemDto({
      ...item.json,
      'UserData': {...?item.userData?.json, 'UnplayedItemCount': left},
    });
  }

  Section _buildGroup(HereGroup group) {
    final HereGroup(:item) = group;
    return _row(
      id: 'here-${item.id}',
      item: _cardOf(group),
      detail: _describe(group),
      onSelect: () => openItem(context, item),
      onPlay: group.item.type == BaseItemKind.series ? null : () => playWithKey(context, item),
      onPicture: group.item.type == BaseItemKind.series ? null : pressToPlay(context, item),
      onMore: () => unawaited(
        showItemMenu(
          context,
          item,
          special: [
            if (_here.progressOf(item) == null)
              ItemAction(
                label: t('download_remove'),
                icon: AppIcons.downloaded,
                onSelect: () => removeFromHere(context, item, titles: group.titles),
              ),
          ],
        ),
      ),
    );
  }

  /// The offer for what is all here. What is [unfinished] has its own.
  Section? _buildInsteadOf(HereGroup group, List<DownloadWish> unfinished) {
    final own = {for (final title in group.titles) title.id};
    return _buildInstead('here-${group.item.id}', [
      for (final wish in _here.wishes)
        if (!unfinished.contains(wish)) ...wish.titles.where((title) => own.contains(title.id)),
    ]);
  }

  /// What the server has made in the place of what was chosen, and the way to the files of just that as they are there. Null
  /// where all [titles] are as somebody was told.
  Section? _buildInstead(String id, List<BaseItemDto> titles) {
    final others = [
      for (final title in titles)
        if (describeInstead(title) case final String words) (title: title, words: words),
    ];
    if (others.isEmpty) {
      return null;
    }

    final sizes = {for (final (:title, words: _) in others) title.id: title.mediaSources.first.size ?? 0};
    final size = sizes.values.fold(0, (sum, size) => sum + size);
    return _buildWord(
      id: 'instead-$id',
      words: others.first.words,
      action: t('download_take_original', {'size': formatSize(size)}),
      onSelect: () => unawaited(takeOriginal(context, [for (final (:title, words: _) in others) title])),
    );
  }

  /// Why the server does not make beforehand what somebody wanted so, and the way to have it all the same. Null where
  /// nothing is wrong.
  Section? _buildStuck(DownloadWish wish) {
    final id = 'stuck-${wish.key}';
    if (_here.isNightOver(wish)) {
      return _buildWord(id: id, words: t('download_night_over'));
    }

    final night = _here.nightOf(wish);
    final words = describeStuck(night?.trouble ?? night?.state ?? NightState.made);
    return words == null
        ? null
        : _buildWord(
            id: id,
            words: words,
            action: t('download_now'),
            onSelect: () =>
                unawaited(_here.bringNow(wish, ids: {for (final title in _here.listStuck(wish)) title.id!})),
          );
  }

  /// What is to say about the line above it, with the one thing to do about that, if there is any.
  Section _buildWord({required String id, required String words, String? action, VoidCallback? onSelect}) {
    Widget build(BuildContext context, {required bool isFocused}) => Container(
      padding: Room.marginsOf(context).add(const EdgeInsets.only(bottom: 12)),
      alignment: AlignmentDirectional.centerStart,
      color: isFocused ? Palette.focus : Palette.clear,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedLine(words, style: TextStyles.small.copyWith(color: isFocused ? Palette.onFocus : null)),
          if (action != null)
            FittedLine(action, style: TextStyles.label.copyWith(color: isFocused ? Palette.onFocus : Palette.accent)),
        ],
      ),
    );
    return Section(
      id: id,
      height: (action == null ? 40 : 66) * RoomText.growthOf(context),
      isRow: action != null,
      canFocus: action != null,
      builder: (node, {required isAutofocused}) => onSelect == null
          ? build(context, isFocused: false)
          : SingleStop(focusNode: node, onSelect: onSelect, builder: build),
    );
  }

  String _describe(HereGroup group) => [
    if (group.titles.any(_here.isHeld)) t('download_held'),
    if (group.isHolder)
      plural(switch (group.titles.first.type) {
        BaseItemKind.episode => 'episode_count',
        BaseItemKind.audio => 'song_count',
        _ => 'items',
      }, group.titles.length)
    else if (group.titles.first.remaining case final Duration left)
      formatLeft(left),
    if (group.isWatched && !group.isHeard) t('watched'),
    if (group.size > 0) formatSize(group.size),
    if (_here.findNextOf(group.item) case final DownloadWish wish when wish.isMovingOn)
      t('download_next_kept', {'count': wish.readyCount}),
    ?describeMade(group.titles),
  ].join(' · ');

  Section _buildComing(DownloadWish wish) {
    final progress = _here.sumUp(wish);
    final night = _findNight(wish, progress);
    final item = _here.find(wish.item.id!) ?? wish.item;
    final made = describeMade(wish.titles);
    return _row(
      id: 'coming-${wish.key}',
      item: item,
      name: item.type == BaseItemKind.season ? nameSeason(item) : item.seriesName,
      detail: [
        ?item.episodeCode,
        if (progress.count > 1) t('download_count', {'here': progress.here, 'count': progress.count}),
        if (night != null)
          describeNight(night, now: _services.now())
        else
          describeWaiting(wish, progress) ??
              describeProgress(
                received: progress.received,
                total: progress.total,
                left: _here.getTimeLeft(wish),
                isGuess: wish.titles.any(isCopied),
              ),
      ].join(' · '),
      // By when it is ready matters more, and takes two lines there.
      text: night != null && Room.of(context).isNarrow ? null : made,
      onSelect: () => unawaited(_openComing(wish)),
      onMore: () => unawaited(_openComing(wish)),
      tool: _toolOf(wish, progress, night),
      beside: night == null
          ? ProgressLine(progress: progress.total == 0 ? 0 : min(1, progress.received / progress.total), height: 4)
          : null,
      // On a narrow page the line stands below the words.
      hasMore: night != null || made != null,
    );
  }

  /// How it stands on the server with what that makes beforehand, where nothing else is to say of [wish]: nothing of it
  /// comes right now, or is held up here.
  NightProgress? _findNight(DownloadWish wish, DownloadProgress progress) => switch (progress) {
    _ when wish.isPaused => null,
    (phase: FetchPhase.waiting, problem: null, here: _, count: _, received: _, total: _) => _here.nightOf(wish),
    _ => null,
  };

  /// The one thing that most want of it: to have it wait or go on, or to be rid of what does not come.
  HandTool _toolOf(DownloadWish wish, DownloadProgress progress, NightProgress? night) => switch (progress) {
    _ when wish.isPaused => HandTool(
      icon: AppIcons.download,
      label: t('download_go_on'),
      onPress: () => unawaited(_here.pause(wish, isPaused: false)),
    ),
    _ when night != null && !night.state.isStuck => HandTool(
      icon: AppIcons.download,
      label: t('download_now'),
      onPress: () => unawaited(_here.bringNow(wish)),
    ),
    _ when night != null => _removeTool(wish),
    (problem: null, here: _, count: _, received: _, total: _, phase: _) => HandTool(
      icon: AppIcons.pause,
      label: t('pause'),
      onPress: () => unawaited(_here.pause(wish, isPaused: true)),
    ),
    _ => _removeTool(wish),
  };

  HandTool _removeTool(DownloadWish wish) => HandTool(
    icon: AppIcons.close,
    label: t('download_remove'),
    onPress: () => unawaited(removeFromHere(context, wish.item)),
  );

  Future<void> _openComing(DownloadWish wish) async {
    final progress = _here.sumUp(wish);
    final night = _findNight(wish, progress);
    final hasNetwork = _services.platform.network != null;
    final mayCost = _services.downloads!.mayCost(wish);
    await showActionMenu(
      context,
      title: nameDownload(wish.item),
      actions: [
        if (night == null)
          ItemAction(
            label: t(wish.isPaused ? 'download_go_on' : 'pause'),
            icon: wish.isPaused ? AppIcons.download : AppIcons.pause,
            onSelect: () => _here.pause(wish, isPaused: !wish.isPaused),
          )
        else if (night.state.hasWayOut)
          ItemAction(
            label: t('download_now'),
            detail: t('download_now_about'),
            icon: AppIcons.download,
            onSelect: () => _here.bringNow(wish),
          ),
        if (progress.problem != null && !wish.isPaused)
          ItemAction(label: t('try_again'), icon: AppIcons.replay, onSelect: _services.downloads!.retry),
        if (night != null && _here.listStuck(wish).isNotEmpty)
          ItemAction(label: t('try_again'), icon: AppIcons.replay, onSelect: () => _here.orderAgain(wish)),
        if (hasNetwork)
          ItemAction(
            label: t(mayCost ? 'download_only_wifi' : 'download_over_mobile'),
            icon: AppIcons.phone,
            onSelect: () => _here.allowCost(wish, isAllowed: !mayCost),
          ),
        ?downloadAsAction(context, wish.item),
        ...nextEpisodesActions(context, wish.item),
        ItemAction(label: t('open_details'), icon: AppIcons.info, onSelect: () => openItem(context, wish.item)),
        ItemAction(
          label: t('download_remove'),
          icon: AppIcons.delete,
          onSelect: () => removeFromHere(context, wish.item),
        ),
      ],
    );
  }

  Section _row({
    required String id,
    required BaseItemDto item,
    String? name,
    required String detail,
    String? text,
    required VoidCallback onSelect,
    required VoidCallback onMore,
    bool Function()? onPlay,
    VoidCallback? onPicture,
    HandTool? tool,
    Widget? beside,
    bool hasMore = false,
  }) {
    final size = _pictureOf(item);
    final hasFingers = Hands.canTouch(context);
    final textHeight = hasMore && Room.of(context).isNarrow ? _textHeight : 0;
    return Section(
      id: id,
      height: (PictureRow.extentOf(context, size) + textHeight) * RoomText.growthOf(context),
      isRow: true,
      builder: (node, {required isAutofocused}) => Padding(
        padding: Room.marginsOf(context, inset: PictureRow.inset),
        child: Row(
          children: [
            Expanded(
              child: SingleStop(
                focusNode: node,
                onSelect: onSelect,
                onHold: onMore,
                onPlay: onPlay,
                builder: (context, {required isFocused}) => PictureRow(
                  picture: _drawPicture(item, size),
                  pictureSize: size,
                  title: name ?? item.name ?? '',
                  detail: detail,
                  text: text,
                  onPlay: onPicture,
                  beside: beside,
                  isFocused: isFocused,
                ),
              ),
            ),
            if (hasFingers)
              HandButton.tool(
                tool ?? HandTool(icon: AppIcons.more, label: t('more'), onPress: onMore),
                size: 48,
                iconSize: 24,
              ),
          ],
        ),
      ),
    );
  }
}

/// How much room there is, and how much of it is taken by what is here.
class _RoomLine extends StatelessWidget {
  const _RoomLine({required this.place, required this.own});

  /// Null until the device has said it.
  final TitlePlace? place;
  final int own;

  @override
  Widget build(BuildContext context) {
    final (free, total) = (place?.free ?? 0, place?.total ?? 0);
    double shareOf(int bytes) => total == 0 ? 0 : bytes / total;
    return Padding(
      padding: Room.marginsOf(context).add(const EdgeInsets.only(top: 8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: CustomPaint(
                painter: _RoomPainter(
                  own: shareOf(own),
                  used: shareOf(total - free),
                  isMirrored: Directionality.of(context) == TextDirection.rtl,
                ),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            spacing: 12,
            children: [
              Flexible(
                flex: 2,
                child: FittedLine(t('download_room_own', {'size': formatSize(own)}), style: TextStyles.small),
              ),
              if (place case TitlePlace(:final isCard))
                Flexible(
                  flex: 3,
                  child: FittedLine(
                    t(isCard ? 'download_room_card' : 'download_room', {'share': describeShare(free, of: total)}),
                    style: TextStyles.small,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoomPainter extends CustomPainter {
  const _RoomPainter({required this.own, required this.used, required this.isMirrored});

  final double own;
  final double used;
  final bool isMirrored;

  @override
  void paint(Canvas canvas, Size size) {
    void fill(double share, Color color) {
      final width = size.width * share.clamp(0, 1);
      canvas.drawRect(
        Rect.fromLTWH(isMirrored ? size.width - width : 0, 0, width, size.height),
        Paint()..color = color,
      );
    }

    fill(1, Palette.surfaceRaised);
    fill(used, Palette.textMuted.withValues(alpha: 0.6));
    fill(own, Palette.accent);
  }

  @override
  bool shouldRepaint(_RoomPainter old) => old.own != own || old.used != used || old.isMirrored != isMirrored;
}
