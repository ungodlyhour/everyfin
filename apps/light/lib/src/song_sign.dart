part of 'pages.dart';

/// What plays, before whoever is here in the corner of every page: MusicSign in the client.
class _SongSign {
  _SongSign(this._session) {
    _about = add(root, 'sign-about');
    _state = add(root, 'sign-state');
  }

  final Session _session;
  final web.HTMLElement root = (web.document.createElement('div') as web.HTMLElement)..className = 'music-strip';
  late final web.HTMLElement _about, _state;

  /// Nothing on it moves while somebody looks for a film. Without a [song] that is on its way.
  void update(BaseItemDto? song) {
    _fill(_about, song?.id ?? '', () => _tell(song));
    final state = _stateOf(song);
    _fill(_state, state ?? 'waiting', () => state == null ? waiting(_state) : add(_state, 'glyph $state'));
  }

  String? _stateOf(BaseItemDto? song) {
    if (song == null || _session.listening.isFetching.value) return null;
    if (_session.listening.hasFailed) return 'error';
    return _session.playback.state.value.phase == PlaybackPhase.paused ? 'pause' : 'playing';
  }

  void _tell(BaseItemDto? song) {
    final side = size('signCover');
    if (song != null) _addCover(_about, _session, song.poster, 'album', width: side, height: side);
    final words = add(_about, 'sign-words');
    add(words, 'type-small', song?.name ?? t('music_loading'));
    if (song != null && song.artistLine.isNotEmpty) add(words, 'type-small sign-artist', song.artistLine);
  }
}
