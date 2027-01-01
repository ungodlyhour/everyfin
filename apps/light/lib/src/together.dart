part of 'pages.dart';

/// Watching with others: RemoteHost and SessionHost in the client. Nothing of it is there before somebody wants to.
class _Together {
  _Together(this.app, this.session) {
    _group
      ..notices.listen(_tell)
      ..isAside.listen((isAside) {
        if (isAside && session.group.value?.isLost == false) _say(t('group_aside'));
      });
    session
      ..player.state.listen((_) => _follow())
      ..listening.starts.listen((_) => _followMusic());
  }

  final App app;
  final Session session;
  SyncPlay get _group => session.together;
  bool get _isWanted => session.group.value != null && app.session == session;

  void open() {
    final page = app.current!;
    final over = _overlay(page, 'item-menu');
    // A film goes on below it.
    over.behind = page;
    _GroupPanel(over, this);
  }

  void join(String? id) {
    _say(t('group_joining'));
    unawaited(id == null ? _group.create(t('group_name', {'name': session.person.userName})) : _group.join(id));
  }

  void _follow() {
    if (_isWanted) app._bringUp(session);
  }

  void _followMusic() {
    if (_isWanted) app.stripFor(session).bringUp();
  }

  void _tell(GroupNotice notice) {
    final isAboutMember = notice.kind == GroupNoticeKind.memberJoined || notice.kind == GroupNoticeKind.memberLeft;
    _say(describeGroupNotice(notice), subject: isAboutMember ? notice.name : 'group');
    app._stage?.checkWait();
  }

  void _say(String text, {String subject = 'group'}) => app.toasts.show(text, icon: 'group', subject: subject);
}

extension on App {
  _Together togetherFor(Session session) => _together ??= _Together(this, session);

  /// For the menus of a person and of what plays. Null for whoever may not watch with others.
  _Option? _watchTogether(Session session) => session.profile.canJoinGroups
      ? _option(
          t('watch_together'),
          () => togetherFor(session).open(),
          detail: session.group.value?.name,
          icon: 'group',
        )
      : null;
}

/// The groups to join, or the one this TV is in: openGroups in the client.
class _GroupPanel extends _PlayingOptions {
  _GroupPanel(Page page, this._together) : super(page, _together.session, page.root, page.back) {
    page.press = press;
    final leave = page.leave;
    page.leave = () {
      _rest();
      leave();
    };
    _stops = [
      session.group.listen((_) => _isListed ? _begin() : null),
      _group.isAside.listen((_) => _isListed ? _begin() : null),
    ];
    _refresh = Timer.periodic(delay('panelRefresh'), (_) => unawaited(_look()));
    _begin();
  }

  final _Together _together;
  SyncPlay get _group => session.together;
  late final List<Action> _stops;
  late final Timer _refresh;

  /// What can be chosen in the list, while that is there and not the settings.
  List<String> _names = const [];
  bool _isListed = false;
  static const _create = 'create', _settings = 'settings', _comeBack = 'comeBack', _leave = 'leave';

  /// It changes with the group, also below the song that plays.
  @override
  void highlight(web.HTMLElement row) => page.select(row);

  void _rest() {
    _refresh.cancel();
    for (final stop in _stops) {
      stop();
    }
  }

  @override
  void closed() {
    _rest();
    super.closed();
  }

  void _begin() {
    _isListed = true;
    if (session.group.value case final group?) return _showOwn(group);
    _names = const [];
    _load();
  }

  void _load() {
    unawaited(load(t('watch_together'), _group.getGroups, _show));
  }

  Future<void> _look() async {
    if (!page.isSeen || !_isListed || _names.isEmpty || session.group.value != null) return;
    try {
      final found = await _group.getGroups();
      if (page.active && _isListed && session.group.value == null) _show(found);
    } on ApiException {
      // It stays as it is until the next time.
    }
  }

  void _show(List<GroupInfoDto> groups) {
    _offer({
      for (final group in groups)
        group.groupId!: _option(
          group.groupName ?? '',
          () => _join(group.groupId),
          detail: describeOtherGroup(group),
          icon: 'group',
        ),
      if (_group.canCreate)
        _create: _option(t('group_new'), () => _join(null), detail: t('group_new_detail'), icon: 'add'),
    });
    if (groups.isNotEmpty) return;
    _write([(style: 'type-body', text: _group.canCreate ? t('groups_none_yet') : t('groups_none'))]);
  }

  void _showOwn(Group group) {
    _offer({
      if (_group.isAside.value) _comeBack: _option(t('group_come_back'), _closeFor(_group.comeBack), icon: 'play'),
      _leave: _option(t('group_leave'), _closeFor(() => unawaited(_group.leave())), icon: 'signOut'),
    });
    _write([(style: 'type-heading', text: group.name), (style: 'type-body', text: describeOwnGroup(group))]);
  }

  /// Somebody who has moved stays where they are, whatever comes or goes around it.
  void _offer(Map<String, _Option> options) {
    final all = {...options, _settings: _option(t('settings'), _openSettings, icon: 'settings')};
    final names = [...all.keys];
    final focus = _names.isEmpty ? 0 : followHighlight(at, from: _names, to: names);
    menu(t('watch_together'), [...all.values], focus: focus);
    _names = names;
  }

  void _write(List<({String style, String text})> lines) {
    final place = add(root!, 'group-words');
    for (final (:style, :text) in lines) {
      add(place, style, text);
    }
    root!.insertBefore(place, root!.querySelector('.clip'));
  }

  /// First, because joining can bring up a video.
  void Function() _closeFor(Action act) => () {
    closed();
    act();
  };

  void _join(String? id) => _closeFor(() => _together.join(id))();

  void _leaveSettings() {
    _isListed = true;
    _names = const [_settings];
    at = 0;
    final group = session.group.value;
    group == null ? _load() : _showOwn(group);
  }

  void _openSettings([int focus = 0]) {
    _isListed = false;
    final GroupSettings(:isCatchingUp, :catchUpAfter, :lead, :isWaitedFor) = _group.settings;
    _Option flag(int at, Setting<bool> setting, String name, String icon) => _option(
      name,
      () {
        setting.value = !setting.value;
        _openSettings(at);
      },
      isOn: setting.value,
      icon: icon,
    );
    _Option pick(int at, Setting<int> setting, String name, String icon, List<int> values, String Function(int) tell) =>
        _option(
          name,
          () => show(name, [
            for (final value in values)
              (
                name: tell(value),
                on: value == setting.value,
                choose: () {
                  setting.value = value;
                  _openSettings(at);
                },
              ),
          ], onBack: () => _openSettings(at)),
          chosen: tell(setting.value),
          leadsOn: true,
          icon: icon,
        );
    menu(
      t('settings'),
      [
        flag(0, isCatchingUp, t('group_catch_up'), 'next'),
        pick(1, catchUpAfter, t('group_catch_up_after'), 'timer', groupSteps, describeGroupStep),
        pick(2, lead, t('group_lead'), 'volume', groupLeads, describeGroupLead),
        flag(3, isWaitedFor, t('group_waits'), 'pause'),
      ],
      focus: focus,
      onBack: _leaveSettings,
    );
  }
}

/// Says over the video why a group stands still, and together with the controls who is watching: GroupBadge in the client.
class _GroupBadge {
  _GroupBadge(this._page, this._session, {required this.hasControls, required this.hasRoom}) {
    _stop = _session.group.listen((_) => draw());
  }

  final Page _page;
  final Session _session;
  final bool Function() hasControls, hasRoom;
  late final Action _stop;
  late final _root = add(_page.root, 'group-badge');
  late final _sign = add(_root, 'glyph group');
  late final _words = add(_root, 'type-label');

  void draw() {
    final group = _session.group.value;
    if (group == null && !_isThere) return;
    _isThere = true;
    final words = group == null || !hasRoom() ? '' : describeOverVideo(group, hasControls: hasControls());
    _sign.concealed = _root.concealed = words.isEmpty;
    _write(_words, words);
  }

  bool _isThere = false;

  void dispose() => _stop();
}

/// The way to the group for as long as this TV is in one, between the face and the places.
class _GroupStop {
  _GroupStop(this._bar, this._face);

  final _Bar _bar;
  final web.HTMLElement _face;
  web.HTMLElement? _button;
  bool isSelected = false;

  void update() {
    final isThere = _bar.places.session.group.value != null;
    if (isThere == (_button != null)) return;
    if (isThere) {
      final button = _button = add(_face.parentElement!, 'button symbol to-group');
      add(button, 'glyph group');
      _face.insertAdjacentElement('afterend', button);
      return;
    }

    _button!.remove();
    _button = null;
    if (!isSelected) return;
    isSelected = false;
    _bar._select();
  }

  /// Returns whether nothing else is to be done for this key.
  bool press(Key key) {
    final button = _button;
    final places = _bar.places;
    if (!isSelected) {
      final isOnWay = places.at == 0 && key == Key.right || places.at == 1 && key == Key.left;
      if (button == null || !isOnWay) return false;
      isSelected = true;
      places.at = 0;
      _bar.page.highlight(button);
      return true;
    }

    if (key == Key.ok) {
      _bar.page.app.togetherFor(places.session).open();
      return true;
    }

    isSelected = false;
    if (key != Key.left) return false;
    _bar._select();
    return true;
  }
}
