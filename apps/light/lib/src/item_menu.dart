part of 'pages.dart';

/// Something in a menu that only the page it is on knows of.
typedef MenuChoice = ({String icon, String label, Action choose});

/// What can be done with something, at the side of a page: showActionMenu in the client. It opens at once.
class _ActionMenu extends _Drawer {
  _ActionMenu(super.source, this.title, {super.around = 'item-menu'});

  final String title;
  bool _hasMoved = false;

  /// Somebody who has not moved yet is on whatever comes first now.
  void offer(List<_Option> actions) {
    final before = [for (final choice in choices) choice.name];
    final names = [for (final action in actions) action.name];
    ask(
      title,
      actions,
      focus: _hasMoved ? followHighlight(at, from: before, to: names) : 0,
    );
  }

  /// When all there is to do takes a request, what that brings takes the place of the rest.
  Future<void> complete(Future<List<_Option>> Function() find) async {
    try {
      final actions = await find();
      if (page.active) offer(actions);
    } on Exception catch (error) {
      page.app.platform.log.error('The rest of the menu did not load', error);
    }
  }

  @override
  void press(Key key) {
    _hasMoved = _hasMoved || key == Key.up || key == Key.down;
    super.press(key);
  }
}

extension ItemMenus on App {
  /// The menu for holding OK on [item], or for More on the page about it, which has [pageId] then. Nothing leads to where
  /// somebody is already. [back] shows the page anew, also after something has changed, unless [onChange] is for that.
  /// [onGone] is for when the server has nothing left of it.
  void itemMenu(
    Session session,
    BaseItemDto item,
    Action back, {
    String? pageId,
    Action? onChange,
    Action? onGone,
    Action? onPlay,
    List<MenuChoice> special = const [],
  }) {
    if (item.isOutside) return outsideMenu(session, item, back);
    if (broadcastMenu(session, item, back)) return;
    final page = current!;
    List<_Option> list(BaseItemDto item) => _ItemActions(
      page,
      session,
      item,
      back,
      pageId: pageId,
      onChange: onChange,
      onGone: onGone,
      onPlay: onPlay,
    ).all(special);
    final menu = _ActionMenu(page, item.name ?? '')..offer(list(item));
    // Some of it, such as whether it may be deleted, a card does not know.
    if (item.id != pageId) unawaited(menu.complete(() async => list(await session.library.getItem(item.id!))));
  }

  /// Whether there is anything in the menu of the page about [item].
  bool hasItemMenu(Session session, BaseItemDto item, {List<MenuChoice> special = const []}) =>
      _ItemActions(current!, session, item, () {}, pageId: item.id).all(special).isNotEmpty;

  /// The heart, for the menu of a page that has no button for it.
  MenuChoice favoriteChoice(Session session, BaseItemDto item, Action back) {
    final option = _ItemActions(current!, session, item, back).favorite;
    return (icon: option.icon!, label: option.name, choose: option.choose);
  }

  MusicStrip stripFor(Session session) => music ??= MusicStrip(this, session);
}

/// What can be done with an item wherever it is shown, in the order and the words of the client: itemActions there.
class _ItemActions {
  _ItemActions(this.page, this.session, this.item, this.back, {this.pageId, Action? onChange, this.onGone, this.onPlay})
    : renew = onChange ?? back;

  final Page page;
  final Session session;
  final BaseItemDto item;
  final Action back, renew;
  final String? pageId;
  final Action? onGone;

  /// How it plays from a list that has a way of its own for that, also on another device.
  final Action? onPlay;
  App get app => page.app;
  bool get _isOwnPage => item.id == pageId;
  bool get _canPlay => item.canPlay && session.profile.canPlayMedia;

  List<_Option> all(List<MenuChoice> special) => [
    if (!_isOwnPage) ..._plays else if (item.isMusic && !item.isSong) ...queueing,
    for (final (:icon, :label, :choose) in special) _option(label, choose, icon: icon),
    if (!_isOwnPage) ...[
      // Songs have no page.
      if (!item.isSong) _option(t('open_details'), _open, icon: 'info'),
      if (item.canMarkPlayed)
        _option(
          describeMark(item),
          () => _change(() => session.library.setPlayed(item.id!, isPlayed: !item.isPlayed)),
          icon: item.isPlayed ? 'watched' : 'check',
        ),
      if (item.canFavorite) favorite,
    ],
    if (_canPlay)
      _option(t('play_on'), () => unawaited(app.othersFor(session).send(item, back, onPlay: onPlay)), icon: 'cast'),
    if (session.care.canPut(item))
      _option(t('care_more'), () => unawaited(app.openCare(session, back, title: item)), icon: 'home'),
    ...lists,
    ..._links,
    ...files,
  ];

  _Option get favorite => _option(
    item.isFavorite ? t('favorite_remove') : t('favorite_add'),
    () => _change(() => session.library.setFavorite(item.id!, isFavorite: !item.isFavorite)),
    icon: item.isFavorite ? 'favorite' : 'favoriteBorder',
  );

  List<_Option> get _plays {
    if (_canRead(session, item)) {
      return [
        _option(describeReading(item), () => app.read(session, item, back), icon: 'book'),
        if (item.isStarted) _option(t('read_from_start'), () => app.readFromStart(session, item, back), icon: 'replay'),
      ];
    }
    if (!_canPlay) return const [];
    final isResumable = !item.isHolder && item.resumePosition > Duration.zero;
    return [
      _option(
        isResumable ? t('resume_now') : t('play'),
        onPlay ?? () => app.playCard(session, item, back),
        icon: 'play',
      ),
      if (isResumable)
        _option(t('play_from_start'), () => app.playCard(session, item, back, restart: true), icon: 'replay'),
      if (item.isHolder) _option(t('shuffle'), _shuffle, icon: 'shuffle'),
      ...queueing,
      if (item.isMusic) _option(t('instant_mix'), () => unawaited(app.stripFor(session).playMix(item)), icon: 'mix'),
    ];
  }

  /// What can be done with music while other music plays.
  List<_Option> get queueing {
    if (!session.hasPlayer || session.listening.song.value == null || !(item.isMusic || item.isHeard)) return const [];
    return [
      _option(t('play_after_this'), () => session.listening.addToQueue(item, isNext: true), icon: 'next'),
      _option(t('queue_add'), () => session.listening.addToQueue(item), icon: 'queue'),
    ];
  }

  void _shuffle() =>
      item.isMusic ? unawaited(app.stripFor(session).shuffle(item)) : app.playList(session, item, back, shuffle: true);

  void _open() => item.type == BaseItemKind.photo ? app.photoInfo(session, item) : app.title(session, item, back);

  void _change(Future<void> Function() work, {String? done}) => unawaited(_alter(page, work, renew, done: done));

  /// The way to whatever it is part of.
  List<_Option> get _links {
    _Option? link(String label, String icon, BaseItemDto to) => to.id == null || to.id == pageId || to.type == item.type
        ? null
        : _option(label, () => app.title(session, to, back), icon: icon);

    return [
      ?link(t('go_to_series'), 'series', item.seriesCard),
      ?link(
        t('go_to_season'),
        'folder',
        BaseItemDto.of(
          id: item.seasonId,
          type: BaseItemKind.season,
          name: item.seasonName,
          seriesId: item.seriesId,
          seriesName: item.seriesName,
        ),
      ),
      ?link(t('go_to_album'), 'album', item.albumCard),
      for (final artist in item.artistCards) ?link(t('go_to_artist', {'name': artist.name ?? ''}), 'person', artist),
    ];
  }
}
