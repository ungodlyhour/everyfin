part of 'pages.dart';

/// Where an item is, or can be put: _listActions in the client.
extension _ItemLists on _ItemActions {
  List<_Option> get lists => [
    if (PinnedRow.canBe(item)) _pin,
    if (session.continuing.canRemove(item)) ...[
      _takeOut(item),
      if (item.type == BaseItemKind.episode && item.seriesId != null) _takeOut(item.seriesCard),
    ] else if (item.canPlay && !item.isHolder && item.isInProgress)
      _takeOut(item, detail: t('remove_from_continue_detail'), forget: () => session.editor.forgetPosition(item.id!)),
    if (item.canJoinPlaylist) _option(t('add_to_playlist'), _addToPlaylist, icon: 'playlistAdd'),
    if (item.canJoinCollection && session.profile.canManageCollections)
      _option(t('add_to_collection'), _addToCollection, icon: 'collection'),
  ];

  _Option get _pin {
    final rows = session.home.rows;
    if (rows.has(item)) return _option(t('home_unpin'), () => rows.remove(item.id!), icon: 'home');
    return _option(t('home_pin'), () {
      rows.pin(item);
      app.toasts.show(t('home_pinned'), subject: 'home', icon: 'home');
    }, icon: 'home');
  }

  _Option _takeOut(BaseItemDto item, {String? detail, Future<void> Function()? forget}) {
    final isSeries = item.type == BaseItemKind.series;
    return _option(
      isSeries ? t('remove_series_from_continue') : t('remove_from_continue'),
      () => unawaited(_leave(item, forget)),
      detail: isSeries ? t('remove_series_from_continue_detail') : detail,
      icon: 'close',
    );
  }

  Future<void> _leave(BaseItemDto item, Future<void> Function()? forget) async {
    bool isHere() => app.session == session;
    await _alter(page, () async {
      final taken = await session.continuing.takeOut(item, isWanted: isHere, forget: forget);
      if (taken != null && taken.isKept && isHere()) app.toasts.show(t('removed_from_continue'));
    }, renew);
  }

  void _addToPlaylist() {
    final playlists = session.playlists;
    _chooseList(
      t('add_to_playlist'),
      newLabel: t('new_playlist'),
      nameTitle: t('playlist_name'),
      getAll: playlists.getEditable,
      add: playlists.add,
      create: playlists.create,
    );
  }

  void _addToCollection() {
    final collections = session.collections;
    _chooseList(
      t('add_to_collection'),
      newLabel: t('new_collection'),
      nameTitle: t('collection_name'),
      getAll: collections.getAll,
      add: collections.add,
      create: collections.create,
    );
  }

  /// Puts the item in one of the lists that are there, or in a new one with a name.
  void _chooseList(
    String title, {
    required String newLabel,
    required String nameTitle,
    required Future<List<BaseItemDto>> Function() getAll,
    required Future<void> Function(String id, List<String> itemIds) add,
    required Future<void> Function(String name, {List<String> itemIds}) create,
  }) {
    String describeDone(String name) => t('added_to', {'name': name});

    void name() =>
        _askForName(page, nameTitle, (name) => create(name, itemIds: [item.id!]), renew, describeDone: describeDone);

    final isNew = _option(newLabel, name, icon: 'add');
    final menu = _ActionMenu(page, title)..offer([isNew]);
    unawaited(
      menu.complete(() async {
        var all = const <BaseItemDto>[];
        try {
          all = await getAll();
        } on Exception catch (error) {
          app.toasts.show(_explain(error));
        }
        return [
          isNew,
          for (final list in all)
            // It cannot go into itself.
            if (list.id != item.id)
              _option(
                list.name ?? '',
                () => unawaited(_attempt(page, () => add(list.id!, [item.id!]), done: describeDone(list.name ?? ''))),
              ),
        ];
      }),
    );
  }
}

/// Asks what a list is to be called, over [page], and then does [work], after which [renew] makes that anew. Nothing comes
/// of a list without a name.
void _askForName(
  Page page,
  String title,
  Future<void> Function(String name) work,
  Action renew, {
  String initial = '',
  String Function(String name)? describeDone,
}) {
  final form = _above(page, 'credentials');
  _typeOn(form, title, (text) {
    form.back();
    final name = text.trim();
    if (name.isNotEmpty) unawaited(_alter(page, () => work(name), renew, done: describeDone?.call(name)));
  }, initial: initial);
}
