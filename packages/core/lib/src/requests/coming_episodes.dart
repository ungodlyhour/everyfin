import 'package:jellyfin_api/jellyfin_api.dart';

import 'download.dart';

const _mark = 'coming';

extension ComingEpisode on BaseItemDto {
  /// Whether it only holds the place of an episode that is on its way. Our server knows nothing of it.
  bool get isComing => id?.startsWith('$_mark-') ?? false;
}

/// The [episodes] of a [season], with those of [download] where they belong by their number. What the server lists already,
/// here or missing, stays as it is.
List<BaseItemDto> withComing(List<BaseItemDto> episodes, Download? download, {required int? season}) {
  final coming = season == null ? null : download?.ofSeasons([season]);
  if (coming == null) {
    return episodes;
  }

  final all = [...episodes];
  for (final (season: _, :number, :name) in coming.episodes) {
    bool isOf(BaseItemDto episode) => (episode.parentIndexNumber ?? season) == season && episode.indexNumber != null;
    bool isListed(BaseItemDto episode) =>
        isOf(episode) && episode.indexNumber! <= number && number <= (episode.indexNumberEnd ?? episode.indexNumber!);
    if (all.any(isListed)) {
      continue;
    }

    // Specials among them stay where they are.
    final before = all.lastIndexWhere((episode) => isOf(episode) && episode.indexNumber! < number);
    final after = all.indexWhere((episode) => isOf(episode) && episode.indexNumber! > number);
    final place = before >= 0 ? before + 1 : (after >= 0 ? after : all.length);
    all.insert(place, _newPlace(season: season!, number: number, name: name));
  }
  return all;
}

BaseItemDto _newPlace({required int season, required int number, required String? name}) => BaseItemDto.of(
  id: '$_mark-$season-$number',
  type: BaseItemKind.episode,
  name: name,
  parentIndexNumber: season,
  indexNumber: number,
  locationType: LocationType.virtual,
);
