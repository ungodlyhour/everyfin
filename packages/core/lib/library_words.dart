import 'package:jellyfin_api/jellyfin_api.dart';

import 'core.dart';
import 'format.dart';
import 'live_words.dart';
import 'words.dart';

String describeSection(LibrarySection section, BaseItemDto view) => switch (section) {
  LibrarySection.films => t('films'),
  LibrarySection.series => t('series'),
  LibrarySection.musicVideos => t('music_videos'),
  LibrarySection.folders => t('folders'),
  LibrarySection.suggestions => t('suggestions'),
  LibrarySection.upcoming => t('upcoming'),
  LibrarySection.mixed => t('films_and_series'),
  LibrarySection.favorites => t('favorites'),
  LibrarySection.episodes => t('episodes'),
  LibrarySection.collections => t('collections'),
  LibrarySection.genres => t('genres'),
  LibrarySection.studios when view.collectionType == CollectionType.tvshows => t('networks'),
  LibrarySection.studios => t('studios'),
  LibrarySection.playlists => t('playlists'),
  LibrarySection.books => t('books'),
  LibrarySection.authors => t('authors'),
};

String describeShelf(Shelf shelf, {required DateTime today}) {
  final name = {'name': shelf.name ?? ''};
  return switch (shelf.kind) {
    ShelfKind.libraries || ShelfKind.libraryButtons => t('libraries'),
    ShelfKind.continueWatching || ShelfKind.keepWatching => t('continue_watching'),
    ShelfKind.continueListening => t('continue_listening'),
    ShelfKind.continueReading => t('continue_reading'),
    ShelfKind.onNow || ShelfKind.programmes => describeProgrammes(shelf.programmes!),
    ShelfKind.nextUp => t('next_up'),
    ShelfKind.latest => t('latest_in', {'library': shelf.view?.name ?? ''}),
    ShelfKind.recordings => t('recording_now'),
    ShelfKind.recorded => t('recorded'),
    ShelfKind.recordingFolders => t('folders'),
    ShelfKind.playedOften => t('played_often'),
    ShelfKind.playedLast => t('played_last'),
    ShelfKind.becauseWatched => t('because_watched', name),
    ShelfKind.becauseLiked => t('because_liked', name),
    ShelfKind.directedBy => t('directed_by', {'names': shelf.name ?? ''}),
    ShelfKind.starring => t('starring', name),
    ShelfKind.suggestions => t('suggestions'),
    ShelfKind.forYou => t('suggestions_for_you'),
    ShelfKind.bestMatches => t('best_matches'),
    ShelfKind.genre || ShelfKind.pinned || ShelfKind.outsideRow => shelf.name ?? '',
    ShelfKind.day => describeDay(shelf.day!, today: today),
    ShelfKind.itemKind => describeKind(shelf.all!.kinds.first),
    ShelfKind.notInLibrary => t('not_in_library'),
    ShelfKind.waitingRequests => t('waiting_for_approval'),
    ShelfKind.ownRequests => t('your_requests'),
    ShelfKind.trending => t('trending'),
    ShelfKind.popularFilms => t('popular_films'),
    ShelfKind.upcomingFilms => t('upcoming_films'),
    ShelfKind.filmGenres => t('film_genres'),
    ShelfKind.studios => t('studios'),
    ShelfKind.popularSeries => t('popular_series'),
    ShelfKind.upcomingSeries => t('upcoming_series'),
    ShelfKind.seriesGenres => t('series_genres'),
    ShelfKind.networks => t('networks'),
  };
}

/// The name for many of a kind.
String describeKind(BaseItemKind kind) => switch (kind) {
  BaseItemKind.movie => t('films'),
  BaseItemKind.series => t('series'),
  BaseItemKind.season => t('seasons'),
  BaseItemKind.episode => t('episodes'),
  BaseItemKind.musicVideo => t('music_videos'),
  BaseItemKind.boxSet => t('collections'),
  BaseItemKind.playlist => t('playlists'),
  BaseItemKind.studio => t('studios'),
  BaseItemKind.person => t('people'),
  BaseItemKind.musicArtist => t('artists'),
  BaseItemKind.musicAlbum => t('albums'),
  BaseItemKind.audio => t('songs'),
  BaseItemKind.book => t('books'),
  BaseItemKind.audioBook => t('audiobooks'),
  BaseItemKind.liveTvChannel => t('channels'),
  BaseItemKind.liveTvProgram => t('programmes'),
  BaseItemKind.photoAlbum => t('photo_albums'),
  BaseItemKind.photo => t('photos'),
  _ => t('videos'),
};

String describeSort(ItemSort sort) => t('sort_${keyOf(sort)}');

/// The names of the [musicTabs].
Map<String, String> describeMusicTabs() => {
  'suggestions': t('suggestions'),
  'albums': t('albums'),
  'albumartists': t('album_artists'),
  'artists': t('artists'),
  'playlists': t('playlists'),
  'songs': t('songs'),
  'genres': t('genres'),
};

/// Orders that music shares with films have the same names there, unless films call them watched.
String describeMusicSort(MusicSort sort) => switch (sort) {
  MusicSort.albumArtist => t('album_artist'),
  MusicSort.length => t('sort_runtime'),
  MusicSort.played => t('sort_heard'),
  MusicSort.plays => t('sort_most_heard'),
  _ => t('sort_${sort.name}'),
};

String sortLabel(ItemSort sort) => "${t('sort')}: ${describeSort(sort)}";
String filterLabel(int count) => count == 0 ? t('filter') : t('filter_count', {'count': count});
String describeGroup(FilterGroup group) => t('filter_${keyOf(group)}');
String describeChoice(FilterChoice choice) => t('filter_is_${keyOf(choice)}');

String describeFilters(FilterGroup group, FilterChoices choices) {
  final chosen = group.isFromServer ? choices[group] : FilterChoice.of(group).where(choices.has).map(describeChoice);
  return chosen.isEmpty ? t('any') : chosen.join(', ');
}
