import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/clock.dart';
import '../../components/item_card.dart';
import '../../components/room.dart';
import '../../components/row_list.dart';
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
    final caption = _caption(context);
    return PictureRow(
      pictureSize: picture,
      picture: ItemPicture(item: episode, artwork: episode.wide, width: picture.width),
      title: caption.title,
      detail: arrival == null ? caption.detail : null,
      detailBuilder: arrival == null
          ? null
          : (line) => EveryMinute(builder: (context, _) => line(_caption(context).detail!)),
      sign: SessionScope.of(context).here == null
          ? null
          : HereSign(episode.id, padding: const EdgeInsetsDirectional.only(top: 1, end: 6)),
      text: episode.overview,
      onPlay: pressToPlay(context, episode),
      isFocused: isFocused,
      isPlaying: isPlaying,
    );
  }

  Caption _caption(BuildContext context) {
    final Room(:isAmple, :isNarrow) = Room.of(context);
    return captionListed(
      episode,
      ServicesScope.of(context).now(),
      coming: ComingScope.find(context, episode),
      hasLeft: !isAmple,
      hasRating: !isNarrow,
    );
  }
}
