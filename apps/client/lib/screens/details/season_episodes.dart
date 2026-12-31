import 'dart:async';
import 'dart:math';

import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/item_card.dart';
import '../../components/load_view.dart';
import '../../components/section_column.dart';
import '../../components/shelf_row.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../item_menu.dart';
import '../play_item.dart';
import '../requests/coming_episodes.dart';

/// The episodes of one season in a row, starting at the one to watch.
class SeasonEpisodes extends StatelessWidget {
  const SeasonEpisodes({
    super.key,
    required this.seriesId,
    required this.seasonId,
    required this.season,
    required this.currentId,
    required this.lastPlayed,
    required this.pageId,
    required this.place,
    required this.focusNode,
    required this.onSelect,
  });

  static double heightOf(BuildContext context) => ShelfRow.heightFor(context, CardShape.wide);

  final String seriesId;
  final String seasonId;

  /// Its number. Null as long as nobody knows.
  final int? season;
  final String? currentId;

  /// What was played while the page was open. The highlight goes to what comes next.
  final LastPlayed? lastPlayed;

  /// What the page around it is about.
  final String? pageId;

  /// The episode someone is at, also in the other form of the page. Until then it is the one to watch.
  final RowPlace place;
  final FocusNode focusNode;
  final ValueChanged<BaseItemDto> onSelect;

  @override
  Widget build(BuildContext context) {
    final library = SessionScope.of(context).library;
    return LoadView(
      load: () => library.getEpisodes(seriesId: seriesId, seasonId: seasonId),
      reloadOn: library.revision,
      update: (episodes) => [...episodes.map(library.change.applyTo)],
      focusNode: focusNode,
      // The remote can go there already, and is on the right one when they come.
      placeholder: _row(context, null),
      builder: _row,
    );
  }

  Widget _row(BuildContext context, List<BaseItemDto>? loaded) {
    final now = ServicesScope.of(context).now;
    final coming = ComingScope.of(context);
    final episodes = loaded == null ? null : withComing(loaded, coming, season: season);
    return ShelfRow(
      title: t('episodes'),
      items: episodes,
      shape: CardShape.wide,
      caption: (episode) => captionEpisode(episode, now(), coming: ComingScope.find(context, episode)),
      focusNode: focusNode,
      initialIndex: switch ((episodes, place.line)) {
        (null, _) => 0,
        (_, final int line) => line,
        (final episodes?, null) => findCurrent(episodes, currentId: currentId, lastPlayed: lastPlayed),
      },
      restartOn: lastPlayed,
      onHighlight: (episode) => place.line = episodes?.indexOf(episode),
      onSelect: (item) => item.isComing ? tellComing(context, item) : onSelect(item),
      onPlay: (item) => playWithKey(context, item),
      playerOf: (item) => pressToPlay(context, item),
      onHold: (item) =>
          item.isComing ? tellComing(context, item) : unawaited(showItemMenu(context, item, pageId: pageId)),
    );
  }
}

/// Which of [episodes] someone means to watch: what comes after the one that was [lastPlayed] here, or else the one with
/// [currentId]. The first one when that is in another season.
int findCurrent(List<BaseItemDto> episodes, {required String? currentId, required LastPlayed? lastPlayed}) =>
    max(0, lastPlayed?.placeIn(episodes) ?? episodes.indexWhere((episode) => episode.id == currentId));

/// Like any episode of its series, or when it comes out or is here if there is nothing to watch yet.
Caption captionEpisode(BaseItemDto episode, DateTime now, {Download? coming}) => episode.isMissing
    ? (
        title: episode.name ?? (coming == null ? '' : nameByNumber(episode.indexNumber!)),
        detail: [?episode.episodeCode, describeAbsence(episode, now, coming: coming)].join(' · '),
      )
    : captionInSeries(episode);

String describeAbsence(BaseItemDto episode, DateTime now, {Download? coming}) => switch (coming) {
  final coming? => describeComingShortly(coming, now: now).join(' · '),
  null when episode.isUnaired(now) => t('airs_on', {'date': formatDate(episode.premiereDate!)}),
  null => t('not_on_server'),
};
