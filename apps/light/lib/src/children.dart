part of 'pages.dart';

/// Whether this person looks after others here whose time is limited: looksAfterChildren in the client.
bool _looksAfterChildren(Session session) =>
    session.profile.isAdministrator && session.plugin.offer(PluginFeature.limits).value != null;

/// A page about the time that others have. It lies over whatever led there, and follows what they watch meanwhile.
abstract class _TimePage {
  _TimePage(this._over, this.session) {
    _corner(page, session);
    _giveBackSong = _bringSong(page);
    page
      ..resume = _resumeOver(_over, open)
      ..isBegun = (() => _sheet.panel.open)
      ..press = _press;
    _sheet = _SettingSheet(page, session, add(page.root, 'setting-pane'), groups, still: head);
    _stops = [
      children.all.listen((_) => page.whenFree(draw)),
      _WhileSeen(page, every: () => programmeTick, onTurn: () => unawaited(renew())).stop,
    ];
    _sheet.enter();
  }

  final Page _over;
  final Session session;
  late final Page page = _overlay(_over, 'settings alone covering', onClose: _close);
  late final _SettingSheet _sheet;
  late final List<Action> _stops;
  late final Action _giveBackSong;
  Children get children => session.children;

  /// Opens it [over] another page.
  void open(Page over);
  void head(web.HTMLElement parent);
  List<_Group> groups(_PlayingOptions panel);

  void draw() => _sheet.draw();

  /// It goes on by itself, so nobody has to hear that the server did not answer once.
  Future<void> renew() async {
    try {
      await children.load();
    } on Exception catch (error) {
      session.platform.log.debug('Nobody knows how much was watched: $error');
      onFailure(error);
    }
  }

  void onFailure(Exception error) {}

  void _close() {
    _giveBackSong();
    for (final stop in _stops) {
      stop();
    }
  }

  void _press(Key key) {
    if (_sheet.panel.open) return _sheet.panel.press(key);
    if (key == Key.back) return page.back();
    _sheet.isEmpty ? pressEmpty(key) : _sheet.press(key);
  }

  void pressEmpty(Key key) => key == Key.up ? page.upToMusic() : null;
}

/// Everybody whose time an administrator can set, and how it stands with them today: ChildrenPage in the client.
class _ChildrenPage extends _TimePage {
  _ChildrenPage(super.over, super.session) {
    unawaited(_load());
  }

  Exception? _lastFailure;

  /// What was there before counts for more than that it could not be had again.
  Exception? get _failure => children.all.value == null ? _lastFailure : null;

  Future<void> _load() {
    _lastFailure = null;
    draw();
    return renew();
  }

  /// What has gone wrong stays there until there is something else to say.
  @override
  void onFailure(Exception error) {
    _lastFailure = error;
    if (_failure != null) page.whenFree(draw);
  }

  @override
  void open(Page over) => _ChildrenPage(over, session);

  @override
  void head(web.HTMLElement parent) {
    add(parent, 'type-title', t('plugin_limits'));
    add(parent, 'setting-text type-body', t('children_about'));
  }

  @override
  List<_Group> groups(_PlayingOptions panel) => [
    _group([
      for (final child in children.all.value ?? const <ChildTime>[])
        _option(
          child.name,
          () => _ChildPage(page, session, child.id, child.name),
          detail: describeChild(child),
          picture: (row) => _faceOf(session.platform, row, _accountOf(child), _addresses),
          leadsOn: true,
        ),
    ]),
  ];

  /// With their picture when they are on this TV as well.
  Account _accountOf(ChildTime child) {
    final own = session.account;
    final theirs = Account(
      serverId: own.serverId,
      serverName: own.serverName,
      userId: child.id,
      userName: child.name,
      token: null,
    );
    return session.platform.accounts.find(theirs.id) ?? theirs;
  }

  KnownAddresses? get _addresses => session.platform.accounts.addressesOf(session.account.serverId);

  @override
  void draw() {
    super.draw();
    if (!_sheet.isEmpty || !page.active) return;
    final window = _sheet._window!;
    if (_failure case final failure?) {
      final note = add(window, 'empty');
      _sign(note, failure);
      return page.select(_lit(note));
    }
    page.select(null);
    children.all.value == null ? _await(add(window, 'empty')) : add(window, 'type-heading', t('children_none'));
  }

  @override
  void pressEmpty(Key key) => key == Key.ok && _failure != null ? unawaited(_load()) : super.pressEmpty(key);
}

/// How long one of them may watch: more for today with one press, and the time of each day. ChildPage in the client.
class _ChildPage extends _TimePage {
  _ChildPage(super.over, super.session, this._id, this._name);

  final String _id, _name;

  /// From little to much. Somebody who looks for a limit looks for one of these.
  static const _choices = [0, 15, 30, 45, 60, 75, 90, 105, 120, 150, 180, 240, 300, 360];

  ChildTime? get _child => children.find(_id);

  @override
  void open(Page over) => _ChildPage(over, session, _id, _name);

  @override
  void head(web.HTMLElement parent) {
    add(parent, 'type-title', _name);
    final child = _child;
    if (child == null) return;
    add(parent, 'child-stand type-small', describeChild(child));
    final downloads = child.devices == null ? t('child_downloads_none') : t('child_downloads_one');
    add(parent, 'setting-text type-body', '${t('child_about')} $downloads');
    if (child.previousUntil case final until?) {
      add(parent, 'child-notice type-small', t('child_device_previous', {'until': formatDateTime(until.toLocal())}));
    }
  }

  @override
  List<_Group> groups(_PlayingOptions panel) => switch (_child) {
    final child? => [
      if (child.today case final today? when !today.isWholeDay) _group(_today(child), title: t('today')),
      _group(_days(panel, child), title: t('child_days')),
      if (child.today != null && child.devices != null) _group([_device(panel, child)]),
    ],
    null => const [],
  };

  List<_Option> _today(ChildTime child) => [
    _option(t('child_more', {'minutes': timeGift}), () => _give(timeGift), detail: t('child_more_detail')),
    if (child.extra > Duration.zero)
      _option(
        t('child_less', {'minutes': timeGift}),
        () => _give(-timeGift),
        detail: t('child_given', {'time': formatMinutes(child.extra)}),
      ),
  ];

  void _give(int minutes) => unawaited(_attempt(page, () => children.give(_id, minutes)));

  List<_Option> _days(_PlayingOptions panel, ChildTime child) {
    final limit = child.limit;
    _Option day(
      String name,
      String chosen,
      int? now,
      DayLimit Function(int? minutes) change, {
      List<int?> also = const [],
    }) => _option(
      name,
      () => panel.choose<int?>(
        '$_name  ·  $name',
        [
          ...also,
          ...{..._choices, ?now, DayLimit.wholeDay}.toList()..sort(),
        ],
        now,
        (minutes) => minutes == null ? t('child_as_every') : _describe(minutes),
        (minutes) => minutes == now ? null : unawaited(_set(child, change(minutes))),
      ),
      chosen: chosen,
      leadsOn: true,
    );

    return [
      day(
        t('child_every'),
        _describe(limit.every),
        limit.every ?? DayLimit.wholeDay,
        (minutes) => limit.withEvery(minutes == DayLimit.wholeDay ? null : minutes),
      ),
      for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
        day(
          t('weekday_$weekday'),
          limit.days.containsKey(weekday) ? _describe(limit.days[weekday]) : t('child_as_every'),
          limit.days[weekday],
          (minutes) => limit.withDay(weekday, minutes),
          also: const [null],
        ),
    ];
  }

  static String _describe(int? minutes) => switch (minutes) {
    0 => t('child_nothing'),
    null || >= DayLimit.wholeDay => t('child_no_limit'),
    _ => formatLength(Duration(minutes: minutes)),
  };

  /// Changes the limit of [child] as it was when the choices opened.
  Future<void> _set(ChildTime child, DayLimit limit) async {
    // For how many people it is on stands beside the way to this page.
    if (await _attempt(page, () => children.set(child, limit))) unawaited(session.plugin.ask());
  }

  _Option _device(_PlayingOptions panel, ChildTime child) => _option(
    t('downloads'),
    () => _chooseDevice(panel, child),
    detail: switch (child.device) {
      final device? => t('child_device_one', {'device_name': device.name}),
      null => t('child_device_none'),
    },
    leadsOn: true,
  );

  /// What it means stands below the choices, so that nobody makes one without it.
  void _chooseDevice(_PlayingOptions panel, ChildTime child) {
    final ChildTime(:device, devices: known!) = child;
    final now = session.platform.clock.now();
    void choose(AwayDevice? chosen) =>
        chosen?.id == device?.id ? null : unawaited(_attempt(page, () => children.setDevice(child, chosen)));
    final isGone = device != null && known.every((other) => other.id != device.id);
    final devices = [null, if (isGone) device, ...known];
    final options = [
      for (final other in devices)
        _option(
          other?.name ?? t('child_device_none'),
          () => choose(other),
          detail: switch (other) {
            null => null,
            _ when isGone && other == device => t('child_device_gone', {'name': _name}),
            _ => _describeUse(other.seen, now),
          },
        ),
    ];
    panel.show(
      '$_name  ·  ${t('downloads')}',
      [
        for (final (index, option) in options.indexed)
          (name: option.name, on: devices[index]?.id == device?.id, choose: option.choose),
      ],
      look: (index) => options[index],
      foot: device == null && known.isEmpty
          ? t('child_device_first', {'name': _name})
          : t('child_device_about', {'name': _name}),
    );
  }

  static String? _describeUse(DateTime? seen, DateTime now) => switch (seen?.toLocal()) {
    final day? when daysBetween(day, now) <= 0 => t('child_device_today'),
    final day? => t('child_device_seen', {'date': formatDate(day)}),
    null => null,
  };
}
