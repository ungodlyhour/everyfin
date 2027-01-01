import '../library/item_filters.dart';
import '../preferences.dart';
import 'music.dart';
import 'music_query.dart';

/// The tabs of a music library, by what a setting remembers them by. What someone might want to hear comes first. It is
/// rows, and no list.
const musicTabs = <String, MusicKind?>{
  'suggestions': null,
  'albums': MusicKind.albums,
  'albumartists': MusicKind.albumArtists,
  'artists': MusicKind.artists,
  'playlists': MusicKind.playlists,
  'songs': MusicKind.songs,
  'genres': MusicKind.genres,
};

/// The list under a tab of a music [viewId]. Playlists are kept outside the libraries.
MusicQuery musicIn(String viewId, MusicKind kind) =>
    MusicQuery(kind, parentId: kind == MusicKind.playlists ? null : viewId);

/// How someone had a list of music the last time: its order, and in a library also what it was narrowed down by.
class MusicListSettings {
  MusicListSettings({required Music music, required PersonPreferences preferences, required MusicQuery start})
    : _start = start,
      _sort = start.kind.sorts.isEmpty ? null : music.sortOf(start.parentId, start.kind),
      _isReversed = music.isReversed(start.parentId, start.kind),
      _choices = switch (start.parentId) {
        final String id => preferences.listChoices('$id-${start.kind.name}'),
        null => null,
      };

  final MusicQuery _start;
  final Setting<MusicSort>? _sort;
  final Setting<bool> _isReversed;
  final Setting<FilterChoices>? _choices;

  MusicQuery restore() => switch (_sort) {
    null => _start.copyWith(choices: _choices?.value),
    final sort => _start.copyWith(sort: sort.value, isReversed: _isReversed.value, choices: _choices?.value),
  };

  /// Keeps what is different from [before], so that the same list elsewhere stays as it is in all else.
  void save(MusicQuery query, {required MusicQuery before}) {
    if (query.sort != before.sort) _sort?.value = query.sort;
    if (query.isReversed != before.isReversed) _isReversed.value = query.isReversed;
    if (query.choices != before.choices) _choices?.value = query.choices;
  }
}
