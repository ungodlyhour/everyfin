import 'package:core/arrival_words.dart';
import 'package:core/core.dart';
import 'package:core/request_words.dart';
import 'package:flutter/widgets.dart';
import 'package:jellyfin_api/jellyfin_api.dart';

import '../../components/clock.dart';
import '../../components/item_card.dart';
import '../../components/picture_card.dart';
import '../../components/room.dart';
import '../../components/section_column.dart';
import '../../components/shelf_row.dart';
import '../../components/toasts.dart';
import '../../i18n.dart';
import '../../scope.dart';
import '../../theme.dart';
import 'quiet_load.dart';

/// Around the episodes of a series of ours: which of them are on their way.
class ComingScope extends InheritedWidget {
  const ComingScope({super.key, required this.download, required super.child});

  /// Null as long as nobody knows of any.
  final Download? download;

  static Download? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ComingScope>()?.download;

  /// The one of an [episode] that is not here yet. A better version of one that is here is nothing to wait for.
  static Download? find(BuildContext context, BaseItemDto episode) =>
      episode.isMissing ? of(context)?.ofEpisode(episode.parentIndexNumber, episode.indexNumber) : null;

  @override
  bool updateShouldNotify(ComingScope old) => download != old.download;
}

/// A [ComingScope] for the page of a season, which asks for it once everything else is there.
class ComingAround extends StatelessWidget {
  const ComingAround({super.key, required this.seriesId, required this.isReady, required this.child});

  final String? seriesId;
  final bool isReady;
  final Widget child;

  @override
  Widget build(BuildContext context) => QuietLoad<Download>(
    load: () async => seriesId == null ? null : await SessionScope.of(context).requests.getComing(seriesId!),
    isReady: isReady,
    about: seriesId,
    keepsUp: (_) => true,
    builder: (_, download) => ComingScope(download: download, child: child),
  );
}

/// Says what there is to know about an episode that is not here yet, instead of a page that our server does not have.
void tellComing(BuildContext context, BaseItemDto episode) {
  if (ComingScope.find(context, episode) case final download?) {
    _tell(context, download.episodes.single, download);
  }
}

void _tell(BuildContext context, EpisodeRef episode, Download download) {
  final Services(:toasts, :now) = ServicesScope.of(context);
  toasts.show(
    Toast(
      describeDownload(download, now: now()),
      title: [
        describeSeasons([episode.season]),
        _nameEpisode(episode),
      ].join(' · '),
      subject: 'coming',
    ),
  );
}

String _nameEpisode(EpisodeRef episode) => nameByNumber(episode.number);

/// Of an episode that has no name yet.
String nameByNumber(int number) => t('episode_named', {'number': number});

/// The episodes that are on their way, in a row for each season but [except].
List<Section> comingSections(BuildContext context, Download? download, {Set<int?> except = const {}}) {
  final seasons = {for (final episode in download?.episodes ?? const <EpisodeRef>[]) episode.season};
  return [
    for (final season in seasons.difference(except)) _comingSection(context, download!.ofSeasons([season])!, season),
  ];
}

Section _comingSection(BuildContext context, Download download, int season) {
  final size = Room.of(context).strip;
  final episodes = download.episodes;
  Download of(EpisodeRef episode) => download.ofEpisode(episode.season, episode.number)!;
  return Section(
    id: 'coming-$season',
    height: CardShelf.heightFor(context, size),
    builder: (node, {required isAutofocused}) => CardShelf(
      title: t('coming_season', {
        'season': describeSeasons([season]),
      }),
      note: download.isCut ? t('coming_more') : null,
      count: episodes.length,
      size: size,
      focusNode: node,
      idOf: (index) => episodes[index].number,
      onSelect: (index) => _tell(context, episodes[index], of(episodes[index])),
      builder: (context, index, {required isFocused}) =>
          _ComingCard(episode: episodes[index], download: of(episodes[index]), size: size, isFocused: isFocused),
    ),
  );
}

/// One episode on its way. There is no picture of it, so its number takes the place.
class _ComingCard extends StatelessWidget {
  const _ComingCard({required this.episode, required this.download, required this.size, required this.isFocused});

  final EpisodeRef episode;
  final Download download;
  final Size size;
  final bool isFocused;

  @override
  Widget build(BuildContext context) => PictureCard(
    size: size,
    isFocused: isFocused,
    title: [_nameEpisode(episode), ?episode.name].join(' · '),
    detailBuilder: (line) => EveryMinute(builder: (_, now) => line(describeComing(download, now: now).join(' · '))),
    picture: ColoredBox(
      color: Palette.surfaceRaised,
      child: Stack(
        children: [
          Center(
            child: ExcludeSemantics(child: Text('${episode.number}', style: TextStyles.heading)),
          ),
          if (download.progress case final double progress)
            Positioned(left: 8, right: 8, bottom: 8, child: ProgressLine(progress: progress)),
        ],
      ),
    ),
  );
}
