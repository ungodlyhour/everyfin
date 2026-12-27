import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../constants.dart';
import 'item_abilities.dart';
import 'item_facts.dart';
import 'library.dart';

/// What to play one after another, and where to start.
class Lineup {
  const Lineup(this.items, {this.start = 0, this.from = Duration.zero});

  final List<BaseItemDto> items;
  final int start;

  /// Where in the first one to start.
  final Duration from;
}

/// Works out what plays when something is started that holds other things, such as a series or an artist.
class Lineups {
  Lineups({required JellyfinClient client, required Library library}) : _client = client, _library = library;

  static const _music = {BaseItemKind.musicArtist, BaseItemKind.musicAlbum, BaseItemKind.musicGenre};

  /// Not folders but names, which other items carry.
  static const _names = {
    BaseItemKind.musicArtist,
    BaseItemKind.musicGenre,
    BaseItemKind.genre,
    BaseItemKind.studio,
    BaseItemKind.person,
  };
  static const _albumOrder = [
    ItemSortBy.album,
    ItemSortBy.parentIndexNumber,
    ItemSortBy.indexNumber,
    ItemSortBy.sortName,
  ];

  final JellyfinClient _client;
  final Library _library;

  /// In its own order, carrying on from where it was left.
  Future<Lineup> of(BaseItemDto item) => switch (item.type) {
    BaseItemKind.series => _fromNextUp(item),
    BaseItemKind.season => _fromFirstUnwatched(item),
    BaseItemKind.boxSet => _inCollection(item),
    BaseItemKind.playlist => inPlaylist(item.id!),
    BaseItemKind.person => _workOf(item),
    _ => _list(item),
  };

  Future<Lineup> shuffled(BaseItemDto item) => switch (item.type) {
    BaseItemKind.series => _episodes(item.id!, isRandom: true),
    BaseItemKind.season => _episodes(item.seriesId!, seasonId: item.id, isRandom: true),
    BaseItemKind.person => _workOf(item, isRandom: true),
    _ => _list(item, isRandom: true),
  };

  /// Starts at the entry with this [index], where it was left. Whoever saw which [entry] that was gets that one, also when
  /// others have come or gone before it since. Once it has left the playlist, it plays alone.
  Future<Lineup> inPlaylist(String id, {int index = 0, BaseItemDto? entry}) async {
    final first = max(0, index - entriesBefore);
    final items = (await _client.playlist.getPlaylistItems(playlistId: id, startIndex: first, limit: queueLimit)).items;
    int distance(int place) => (first + place - index).abs();
    final places = [
      for (final (place, item) in items.indexed)
        if (entry == null ? distance(place) == 0 : item.id == entry.id) place,
    ]..sort((a, b) => distance(a).compareTo(distance(b)));
    return switch ((places.firstOrNull, entry)) {
      (final int start, _) => Lineup(items, start: start, from: items[start].resumePosition),
      (_, final BaseItemDto gone) => Lineup([gone], from: gone.resumePosition),
      _ => const Lineup([]),
    };
  }

  Future<Lineup> _fromNextUp(BaseItemDto series) async {
    final next = await _library.getSeriesNextUp(series.id!);
    return Lineup(await _startingAt(next), from: next?.resumePosition ?? Duration.zero);
  }

  Future<List<BaseItemDto>> _startingAt(BaseItemDto? episode) async =>
      episode == null ? const [] : [episode, ...await _library.getFollowing(episode)];

  Future<Lineup> _fromFirstUnwatched(BaseItemDto season) async {
    final episodes = (await _episodes(season.seriesId!, seasonId: season.id)).items;
    final start = episodes.indexWhere((episode) => !episode.isPlayed);
    return start < 0 ? Lineup(episodes) : Lineup(episodes, start: start, from: episodes[start].resumePosition);
  }

  Future<Lineup> _episodes(String seriesId, {String? seasonId, bool isRandom = false}) async {
    final page = await _client.show.getEpisodes(
      seriesId: seriesId,
      seasonId: seasonId,
      isMissing: false,
      sortBy: isRandom ? ItemSortBy.random : null,
      limit: seasonId == null ? followingLimit : queueLimit,
    );
    return Lineup(page.items);
  }

  /// Asked for all at once, the server puts films by name and episodes first. So the order of the
  /// collection itself is kept by asking for what is directly in it, and then what is in that.
  Future<Lineup> _inCollection(BaseItemDto collection) async {
    final contents = await _client.library.getItems(parentId: collection.id, limit: queueLimit);
    final items = <BaseItemDto>[];
    for (final item in contents.items) {
      if (items.length >= queueLimit) {
        break;
      }

      if (item.type == BaseItemKind.series) {
        items.addAll(await _startingAt(await _library.getFirstEpisode(item.id!)));
      } else if (item.isHolder) {
        items.addAll((await _list(item)).items);
      } else if (item.canPlay) {
        items.add(item);
      }
    }
    return Lineup([...items.take(queueLimit)]);
  }

  /// What there is to watch with someone, or else the songs they made, such as those of a composer.
  Future<Lineup> _workOf(BaseItemDto person, {bool isRandom = false}) async {
    final videos = await _list(person, isRandom: isRandom);
    return videos.items.isEmpty ? _list(person, isRandom: isRandom, isOfSongs: true) : videos;
  }

  Future<Lineup> _list(BaseItemDto item, {bool isRandom = false, bool isOfSongs = false}) async {
    List<String>? idFor(Set<BaseItemKind> kinds) => kinds.contains(item.type) ? [item.id!] : null;
    final isMusic = isOfSongs || _music.contains(item.type) || item.collectionType == CollectionType.music;
    // The names of episodes start with their number, so without this the first of every series would come first.
    final order = isMusic ? _albumOrder : [ItemSortBy.seriesSortName, ItemSortBy.sortName];
    final page = await _client.library.getItems(
      parentId: _names.contains(item.type) ? null : item.id,
      artistIds: idFor(const {BaseItemKind.musicArtist}),
      genreIds: idFor(const {BaseItemKind.genre, BaseItemKind.musicGenre}),
      studioIds: idFor(const {BaseItemKind.studio}),
      personIds: idFor(const {BaseItemKind.person}),
      recursive: true,
      filters: [ItemFilter.isNotFolder],
      includeItemTypes: isOfSongs ? const [BaseItemKind.audio] : null,
      mediaTypes: [if (!isMusic) MediaType.video, if (isMusic || !_names.contains(item.type)) MediaType.audio],
      isMissing: false,
      collapseBoxSetItems: false,
      sortBy: isRandom ? [ItemSortBy.random] : order,
      limit: queueLimit,
    );
    return Lineup(isRandom ? page.items : _putSpecialsLast(page.items));
  }

  /// By name, the specials of a series come before its first season.
  static List<BaseItemDto> _putSpecialsLast(List<BaseItemDto> items) {
    final ordered = <BaseItemDto>[];
    final specials = <BaseItemDto>[];
    for (final item in items) {
      if (specials.isNotEmpty && item.seriesId != specials.first.seriesId) {
        ordered.addAll(specials);
        specials.clear();
      }
      final isSpecial = item.type == BaseItemKind.episode && item.parentIndexNumber == specialsSeason;
      (isSpecial ? specials : ordered).add(item);
    }
    return [...ordered, ...specials];
  }
}
