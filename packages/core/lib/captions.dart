import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'words.dart';

typedef Caption = ({String title, String? detail});
typedef Captioner = Caption Function(BaseItemDto item);

/// Says which series an episode is from.
Caption captionAnywhere(BaseItemDto item) {
  final name = item.name ?? '';
  return switch (item.type) {
    BaseItemKind.episode => (title: item.seriesName ?? name, detail: _join([item.episodeCode, item.name])),
    BaseItemKind.musicVideo => (title: name, detail: item.albumArtist ?? item.artists.firstOrNull),
    BaseItemKind.book ||
    BaseItemKind.audioBook => (title: name, detail: item.wholeName ?? item.albumArtist ?? item.years),
    BaseItemKind.tvChannel => (title: name, detail: item.channelNumber),
    _ when item.isMusic => (title: name, detail: item.artistLine.isEmpty ? null : item.artistLine),
    _ => (title: name, detail: _join([item.years, _versions(item)])),
  };
}

String? _versions(BaseItemDto item) {
  final count = item.mediaSourceCount ?? 1;
  return count > 1 ? t('versions', {'count': count}) : null;
}

String? _join(List<String?> facts) => facts.nonNulls.isEmpty ? null : facts.nonNulls.join(' · ');

/// For an episode among others of the same series.
Caption captionInSeries(BaseItemDto item) => (
  title: item.name ?? '',
  detail: [?item.episodeCode, if (item.runtime case final Duration runtime) formatRuntime(runtime)].join(' · '),
);

Caption captionOnAir(BaseItemDto item, DateTime now) =>
    (title: item.name ?? '', detail: _join([formatAiring(item, now: now), item.channelName]));

String musicHeading(MusicShelf shelf) => switch (shelf.kind) {
  MusicShelfKind.latest => t('sort_added'),
  MusicShelfKind.recent => t('sort_heard'),
  MusicShelfKind.frequent => t('sort_most_heard'),
  MusicShelfKind.favoriteArtists => t('favorite_artists'),
  MusicShelfKind.favoriteAlbums => t('favorite_albums'),
  MusicShelfKind.favoriteSongs => t('favorite_songs'),
};

String playingSound(PlaybackState playing) {
  final audio = playing.audioStreams.firstOrNull;
  return [
    if (audio != null) ...formatAudio(audio),
    if (playing.method == PlayMethod.transcode) t('music_converted'),
  ].join('   ');
}
