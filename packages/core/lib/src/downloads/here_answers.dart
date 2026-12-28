import 'dart:math';

import 'package:jellyfin_api/jellyfin_api.dart';

import '../library/item_facts.dart';
import 'download_wish.dart';
import 'person_downloads.dart';
import 'watch_note.dart';

/// What can be said about a question without the server. [isWhole] means as much as the server would say, and otherwise
/// only what is on this device.
typedef HereAnswer = ({Object? body, bool isWhole});

/// The questions that the pages and the player ask about titles that are here. Null for any other.
HereAnswer? answerFromHere(PersonDownloads here, String path, Map<String, Object?> query) {
  final uri = Uri.parse(path);
  HereAnswer? whole(Object? body) => body == null ? null : (body: body, isWhole: true);
  return switch (uri.pathSegments) {
    ['Items'] when query['ids'] is List => _listByIds(here, (query['ids']! as List).cast(), query),
    ['Items'] when query['parentId'] is String => _listIn(here, query['parentId']! as String, query),
    ['Items', final id] => whole(here.find(id)?.json),
    // What the server would show before a film is not worth waiting for when the film itself needs no server.
    ['Items', final id, 'Intros'] when here.findFile(id) != null => whole(_cut(const [], const {})),
    ['UserItems', final id, 'UserData'] when here.hasTitle(id) => whole(here.find(id)?.userData?.json),
    ['Playlists', final id, 'Items'] => _list(_findWish(here, DownloadKind.whole, id)?.titles, here, query),
    ['Videos', final id, 'AdditionalParts'] => _list(
      _findWish(here, DownloadKind.title, id)?.titles.skip(1),
      here,
      query,
    ),
    ['Shows', 'NextUp'] when query['seriesId'] is String => _findNext(here, query['seriesId']! as String),
    ['Shows', final id, 'Seasons'] => _listSeasons(here, id, query),
    ['Shows', final id, 'Episodes'] => _listEpisodes(here, id, query),
    _ => null,
  };
}

DownloadWish? _findWish(PersonDownloads here, DownloadKind kind, String id) =>
    here.wishes.where((wish) => wish.kind == kind && wish.item.id == id).firstOrNull;

/// The part of [items] that was asked for, without those that are not here. Null when nothing is.
HereAnswer? _list(Iterable<BaseItemDto>? items, PersonDownloads here, Map<String, Object?> query) {
  final present = [
    for (final item in items ?? const <BaseItemDto>[])
      if (here.findFile(item.id!) != null) ?here.find(item.id!)?.json,
  ];
  return present.isEmpty ? null : (body: _cut(present, query), isWhole: false);
}

/// Of a series that is here, but has nothing of what was asked for.
final HereAnswer _none = (body: _cut(const [], const {}), isWhole: false);

Map<String, Object?> _cut(List<Map<String, Object?>> items, Map<String, Object?> query) {
  final start = min(query['startIndex'] as int? ?? 0, items.length);
  final limit = query['limit'] as int?;
  return {
    'Items': [...items.skip(start).take(limit ?? items.length)],
    'TotalRecordCount': items.length,
    'StartIndex': start,
  };
}

HereAnswer? _listByIds(PersonDownloads here, List<String> ids, Map<String, Object?> query) {
  final found = [for (final id in ids) ?here.find(id)?.json];
  return found.isEmpty ? null : (body: _cut(found, query), isWhole: found.length == ids.length);
}

/// What only says how the answer should look, or in which order, which is that of the album or season here.
const _ofForm = {
  'parentId',
  'recursive',
  'includeItemTypes',
  'mediaTypes',
  'sortBy',
  'sortOrder',
  'fields',
  'enableImages',
  'enableImageTypes',
  'imageTypeLimit',
  'enableUserData',
  'enableTotalRecordCount',
  'startIndex',
  'limit',
};

HereAnswer? _listIn(PersonDownloads here, String parentId, Map<String, Object?> query) {
  final isPlain = query.entries.every((entry) => entry.value == null || _ofForm.contains(entry.key));
  if (!isPlain) {
    return null;
  }

  final whole = _findWish(here, DownloadKind.whole, parentId);
  return _list(
    whole?.titles ?? here.titles.where((title) => title.albumId == parentId || title.seasonId == parentId),
    here,
    query,
  );
}

HereAnswer? _listSeasons(PersonDownloads here, String seriesId, Map<String, Object?> query) {
  final present = {for (final episode in _getEpisodes(here, seriesId)) episode.seasonId};
  final seasons = [...here.parents.where((parent) => present.contains(parent.id))]
    ..sort((a, b) => (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0));
  return seasons.isEmpty ? null : (body: _cut([for (final season in seasons) season.json], query), isWhole: false);
}

List<BaseItemDto> _getEpisodes(PersonDownloads here, String seriesId) =>
    [...here.titles.where((title) => title.seriesId == seriesId && !here.isHeld(title))]..sort(byNumber);

HereAnswer? _listEpisodes(PersonDownloads here, String seriesId, Map<String, Object?> query) {
  final all = _getEpisodes(here, seriesId);
  final (:season, :seasonId, :startItemId, :adjacentTo) = (
    season: query['season'],
    seasonId: query['seasonId'],
    startItemId: query['startItemId'],
    adjacentTo: query['adjacentTo'],
  );
  final wanted = [
    ...all.where(
      (episode) =>
          (season == null || episode.parentIndexNumber == season) && (seasonId == null || episode.seasonId == seasonId),
    ),
  ];
  if (season != null && wanted.isEmpty && all.isNotEmpty) {
    // Whoever looks for where a series starts goes on with the next season then.
    return _none;
  }

  final at = wanted.indexWhere((episode) => episode.id == (startItemId ?? adjacentTo));
  return _list(
    switch ((startItemId, adjacentTo)) {
      (null, null) => wanted,
      _ when at < 0 => null,
      (null, _) => wanted.sublist(max(0, at - 1), min(at + 2, wanted.length)),
      _ => wanted.skip(at),
    },
    here,
    query,
  );
}

/// The rules of the server, as far as its episodes are here: the first unwatched one behind the last that was watched,
/// whatever was left out before or begun elsewhere. When there is none, the server says so too, and the series begins anew.
HereAnswer? _findNext(PersonDownloads here, String seriesId) {
  final episodes = _getEpisodes(here, seriesId);
  if (episodes.isEmpty) {
    return null;
  }

  final placed = [
    for (final episode in episodes)
      if (_findPlace(episode) case final List<int> place) (episode: episode, place: place),
  ]..sort((a, b) => _comparePlaces(a.place, b.place));
  final last = placed.lastIndexWhere((entry) => entry.episode.isPlayed && !entry.episode.isSpecial);
  final next = placed.skip(last + 1).where((entry) => !entry.episode.isPlayed).firstOrNull;
  return next == null ? _none : (body: _cut([next.episode.json], const {}), isWhole: false);
}

/// Where an episode comes in its series: the season, whether before, in or after the rest of that, and its number. A special
/// comes before the episode that it names. Null for one that belongs nowhere, and never comes next.
List<int>? _findPlace(BaseItemDto episode) {
  final number = episode.indexNumber ?? 0;
  if (!episode.isSpecial) {
    return [episode.parentIndexNumber ?? 0, 1, number, 1];
  }

  return switch ((episode.airsAfterSeasonNumber, episode.airsBeforeSeasonNumber, episode.airsBeforeEpisodeNumber)) {
    (final int season, _, _) => [season, 2, number, 0],
    (_, final int season, null) => [season, 0, number, 0],
    (_, final int season, final int other) => [season, 1, other, 0, number],
    _ => null,
  };
}

int _comparePlaces(List<int> a, List<int> b) {
  for (var at = 0; at < min(a.length, b.length); at++) {
    if (a[at] != b[at]) {
      return a[at].compareTo(b[at]);
    }
  }
  return 0;
}

/// What the server is told about a title, as something to write down here. [isPlaying] is null unless it is the player who says
/// it.
typedef HereNote = ({
  String id,
  bool isMoving,
  bool? isPlaying,
  WatchNote Function(WatchNote note, {required BaseItemDto item, required DateTime now, required bool isTold}) change,
});

/// Null for what says nothing about a title.
HereNote? readNote(String method, String path, Object? body) {
  final facts = body is Map<String, Object?> ? body : const <String, Object?>{};
  final playing = facts['ItemId'];
  final ticks = facts['PositionTicks'] as int?;
  final isOn = method == 'POST';
  final isPlaying = facts['IsPaused'] != true;
  return switch (Uri.parse(path).pathSegments) {
    ['Sessions', 'Playing'] when isOn && playing is String => (
      id: playing,
      isMoving: false,
      isPlaying: isPlaying,
      change: (note, {required item, required now, required isTold}) =>
          note.begin(item: item, now: now, isTold: isTold),
    ),
    ['Sessions', 'Playing', 'Progress'] when isOn && playing is String && ticks != null => (
      id: playing,
      isMoving: true,
      isPlaying: isPlaying,
      change: (note, {required item, required now, required isTold}) => note.moveTo(ticks, item: item, now: now),
    ),
    ['Sessions', 'Playing', 'Stopped'] when isOn && playing is String && facts['Failed'] != true => (
      id: playing,
      isMoving: false,
      isPlaying: false,
      change: (note, {required item, required now, required isTold}) =>
          note.moveTo(ticks ?? item.runTimeTicks ?? 0, item: item, now: now),
    ),
    ['UserPlayedItems', final id] => (
      id: id,
      isMoving: false,
      isPlaying: null,
      change: (note, {required item, required now, required isTold}) => note.mark(isPlayed: isOn, now: now),
    ),
    ['UserFavoriteItems', final id] => (
      id: id,
      isMoving: false,
      isPlaying: null,
      change: (note, {required item, required now, required isTold}) => note.like(isFavorite: isOn),
    ),
    ['UserItems', final id, 'UserData'] when isOn => (
      id: id,
      isMoving: false,
      isPlaying: null,
      change: (note, {required item, required now, required isTold}) =>
          note.save(UpdateUserItemDataDto(facts), now: now),
    ),
    _ => null,
  };
}
