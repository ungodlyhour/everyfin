import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/clock.dart';
import '../../components/item_card.dart';
import '../../components/room.dart';
import '../../components/row_list.dart';
import '../../format.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../downloads/here_sign.dart';
import '../play_item.dart';
import '../requests/coming_episodes.dart';

/// One episode under the others of its season, with what it is about. For a mouse and fingers its picture plays it.
class EpisodeRow extends StatelessWidget {
  const EpisodeRow({super.key, required this.episode, required this.isFocused, this.isPlaying = false});

  static Size pictureIn(BuildContext context) =>
      PictureRow.fitPicture(context, Room.of(context).isNarrow ? const Size(136, 77) : const Size(178, 100));

  /// See [PictureRow.extentOf].
  static double extentOf(BuildContext context) => PictureRow.extentOf(context, pictureIn(context));

  final BaseItemDto episode;
  final bool isFocused;
  final bool isPlaying;

  @override
  Widget build(BuildContext context) {
    final picture = pictureIn(context);
    final arrival = ComingScope.find(context, episode)?.firstArrival;
    return PictureRow(
      pictureSize: picture,
      picture: ItemPicture(item: episode, artwork: episode.wide, width: picture.width),
      title: episode.isComing && episode.name == null
          ? nameByNumber(episode.indexNumber!)
          : [?episode.indexNumber?.toString(), ?episode.name].join('. '),
      detail: arrival == null ? _describe(context) : null,
      detailBuilder: arrival == null ? null : (line) => EveryMinute(builder: (context, _) => line(_describe(context))),
      sign: SessionScope.of(context).here == null
          ? null
          : HereSign(episode.id, padding: const EdgeInsetsDirectional.only(top: 1, end: 6)),
      text: episode.overview,
      onPlay: pressToPlay(context, episode),
      isFocused: isFocused,
      isPlaying: isPlaying,
    );
  }

  String _describe(BuildContext context) {
    if (episode.isMissing) {
      final now = ServicesScope.of(context).now();
      return describeMissing(episode, now, coming: ComingScope.find(context, episode));
    }

    final Room(:isAmple, :isNarrow) = Room.of(context);
    final rating = episode.communityRating ?? 0;
    return [
      if (!isAmple && episode.remaining != null)
        formatLeft(episode.remaining!)
      else if (episode.runtime case final Duration runtime)
        formatRuntime(runtime),
      if (episode.premiereDate case final DateTime date) formatDate(date),
      if (rating > 0 && !isNarrow) t('rating', {'rating': formatNumber(rating, decimals: 1)}),
    ].join(' · ');
  }
}
