part of 'pages.dart';

/// Between a choice and how it stands, as wide as it is in the client.
const _apart = '\u{A0} · \u{A0}';

/// What can be done with the song that plays, with one that is to follow and with all of them.
extension PlayingMenus on NowPlaying {
  App get _app => strip.app;
  PlayQueue get _queue => player.queue;
  List<QueueEntry> get _entries => _queue.state.value.entries;

  /// Whoever goes on to another page comes back to this, over the page that was there before the one below it.
  Action get _back {
    final leave = _app._beyond(page);
    return () {
      leave();
      strip.open();
    };
  }

  /// What plays can have ended meanwhile, and this with it.
  void _renew() => strip._playing?.update();

  void openMenu() {
    final item = strip.song!;
    final sleep = sleepDescription(player);
    _app.itemMenu(
      session,
      item,
      _back,
      pageId: item.id,
      onChange: _renew,
      onGone: strip.dismiss,
      special: [
        if (item.isSong) (icon: 'mix', label: t('instant_mix'), choose: () => unawaited(strip.playMix(item))),
        ..._wholeQueue,
        (icon: 'sleep', label: [t('sleep_timer'), ?sleep].join(_apart), choose: panel.sleep.choose),
        if (session.canGoUnnoted)
          (
            icon: 'visibilityOff',
            label: [t('unnoted'), player.isUnnoted.value ? t('on') : t('off')].join(_apart),
            choose: () => player.isUnnoted.value = !player.isUnnoted.value,
          ),
        (icon: 'volume', label: t('music_settings'), choose: panel.musicSettings),
        (
          icon: 'stop',
          label: item.isSong ? t('music_stop') : t('stop'),
          choose: () => strip.control(const ControlPress(ControlButton.stop)),
        ),
      ],
    );
  }

  /// Nothing while it is one song.
  List<MenuChoice> get _wholeQueue => [
    if (_entries.length > 1) ...[
      (icon: 'playlistAdd', label: t('queue_save'), choose: _save),
      (icon: 'delete', label: t('queue_clear'), choose: _queue.keepCurrent),
    ],
  ];

  void _save() {
    final songs = [for (final entry in _entries) entry.item.id!];
    _askForName(
      page,
      t('playlist_name'),
      (name) => session.playlists.create(name, itemIds: songs),
      _renew,
      describeDone: (name) => t('added_to', {'name': name}),
    );
  }

  void openEntry(QueueEntry entry) {
    final item = entry.item;
    final isCurrent = entry == _queue.state.value.current;
    final favorite = _app.favoriteChoice(session, item, () {});
    _app.itemMenu(
      session,
      item,
      _back,
      pageId: item.id,
      onChange: _renew,
      onGone: update,
      special: [
        if (!isCurrent) ...[
          (icon: 'play', label: t('play'), choose: () => unawaited(player.goTo(entry))),
          (icon: 'next', label: t('play_after_this'), choose: () => _moveNext(entry)),
        ],
        if (_entries.length > 1) (icon: 'move', label: t('move'), choose: () => lift(entry)),
        if (!isCurrent) (icon: 'close', label: t('queue_remove'), choose: () => _queue.remove(entry.id)),
        (icon: favorite.icon, label: favorite.label, choose: () => unawaited(session.listening.toggleFavorite(item))),
        ..._wholeQueue,
      ],
    );
  }

  void _moveNext(QueueEntry entry) {
    final from = _entries.indexWhere((other) => other.id == entry.id);
    final current = _queue.state.value.index;
    _queue.move(entry.id, from < current ? current : current + 1);
  }

  void lift(QueueEntry entry) {
    final from = _entries.indexWhere((other) => other.id == entry.id);
    if (from < 0) return;
    lifted = (id: entry.id, from: from);
    at = from;
    update();
  }

  /// While something is moved, the keys carry it.
  void carry(({String id, int from}) entry, Key key) {
    if (key == Key.up || key == Key.down) return _carryBy(entry.id, key == Key.up ? -1 : 1);
    if (key == Key.back) _queue.move(entry.id, at = entry.from);
    lifted = null;
  }

  /// As many lines as are in sight.
  void carryFar(({String id, int from}) entry, int direction) =>
      _carryBy(entry.id, -direction * (side.lastElementChild!.clientHeight ~/ size('songRow')));

  void _carryBy(String id, int step) {
    at = (at + step).clamp(0, _entries.length - 1);
    _queue.move(id, at);
  }

  /// Where this is, or how to move something.
  String describeQueue(QueueState state) =>
      lifted != null ? t('move_help') : t('queue_position', {'number': state.index + 1, 'count': state.entries.length});
}
