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
      final toast = app.toasts.show(t('home_pinned'), subject: 'home');
      toast.insertBefore(add(toast, 'glyph home'), toast.firstChild);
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
    }, back);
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
        app._askForName(nameTitle, back, (name) => create(name, itemIds: [item.id!]), describeDone: describeDone);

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

extension on App {
  /// Asks what a list is to be called, and then does [work]. Nothing comes of a list without a name.
  void _askForName(
    String title,
    Action back,
    Future<void> Function(String name) work, {
    String initial = '',
    String Function(String name)? describeDone,
  }) => typeWords(title, back, (text) {
    final name = text.trim();
    if (name.isEmpty) return back();
    final form = current!;
    unawaited(
      _attempt(form, () => work(name), done: describeDone?.call(name)).then((_) {
        if (form.active) back();
      }),
    );
  }, initial: initial);
}
